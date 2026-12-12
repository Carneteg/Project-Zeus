"""Ägarcitaten i migrationerna 347, 363, 364, 366, 367, 385 och 386 står ordagrant i ägarprotokollet.

Protokollet (docs/zeus/AGARBESLUT.md) ligger i Carneteg/Zeus-private (Tobias 2026-12-10). Proven flyttades hit från
tests/test_migration_<nr>.py oförändrade; de delar som inte kräver protokollet ligger kvar där och körs i Kontrakt.
Körs bara i zeus-privat-prov (se zeus_privat.py). Importerar bara standardbiblioteket och zeus_privat."""
import pathlib
import unittest

import zeus_privat

ROOT = zeus_privat.ROOT


def mig(namn):
    return (ROOT / "supabase/migrations" / namn).read_text(encoding="utf-8")


class Agarcitat(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.agar = zeus_privat.agarbeslut()

    def test_347(self):
        beslut = self.agar
        self.assertIn("## 2026-11-21: 347", beslut)
        self.assertIn('"Alla 85, med veckosummering (Rekommenderas)"', beslut)
        self.assertIn('"Alla 85, med veckosummering (Rekommenderas)"', mig("347_vaktarenden_belagg.sql"))
        # Frågan, alternativets beskrivning och de andra alternativen står ordagrant i protokollet.
        for ord_ in ("Vilka får stängas automatiskt?", "Mergad och grön räcker för att stänga.", '"Utan C-lista och fynd"', '"Utan C-lista"'):
            self.assertIn(ord_, beslut)

    def test_363(self):
        agar = self.agar
        self.assertIn('| 19:45 | "ja enig, kör på detta men glöm inte det andra du skall göra" |', agar)
        for t in ('punkt 1 "starkaste modellen planerar"', 'punkt 2 "arbetsfördelare"', 'punkt 4 "mått på självständighet"',
                  'punkt 5 "framförhållning"'):
            self.assertIn(t, agar)
        # Tobias 2026-11-26: taken, ordagrant, överst.
        self.assertLess(agar.index("## 2026-11-26: tak för 363"), agar.index("## 2026-11-25"))
        for t in ('| 07:15 | "1. Ja höj till 25kr" |', '| 07:15 | "2. Godtaget" |',
                  '| 07:15 | "3. Vi höjer till 2kr så att det inte är ett problem" |'):
            self.assertIn(t, agar)

    def test_364(self):
        self.assertIn('| 13:45 CET | Ägarens rapport av torrkörningen', self.agar)
        self.assertIn('| 19:45 CET | "ja enig, kör på detta men glöm inte det andra du skall göra" |', self.agar)

    def test_366(self):
        self.assertIn('| 14:15 CET | "Denna har jag svarat på flera gånger Elpriskollens nio frågor i Beslutskön (en rad per fråga)." |',
                      self.agar)

    def test_367(self):
        agar = self.agar
        self.assertIn("\n## 2026-11-26: en stoppad del planeras om (migration 367)\n", agar)
        self.assertIn('| 20:30 CET | "återigen fastnar zeus" |', agar)
        self.assertIn('| 20:40 CET | Frågeformulär om Polymorphic: "Ersätt v5, Zeus planerar om (Rekommenderas)" |', agar)
        self.assertIn("byggplaner och byggorder ändras bara via Zeus funktioner", agar)
        self.assertIn("Inget drift-ja är givet.", agar)
        self.assertIn('| 22:20 CET | Frågeformulär om räckvidden: "Alla stopp planeras om (Rekommenderas)".', agar)
        self.assertIn("367 ersätter 339:s Ja/Nej-fråga", agar)
        self.assertNotIn("Svaret är ett bygg-ja för 367", agar)

    def test_385(self):
        rubrik = "## 1/12 2026: G0, ett ägaruppdrag på en mening blir ett idékort utan kundbevis (385)"
        beslut = self.agar.split("\n" + rubrik + "\n", 1)[1].split("\n## ", 1)[0]
        self.assertIn('"Rätta Zeus, kör om G0 (Recommended)"', beslut)
        self.assertIn("G0 stannade vid idéintaget: Zeus kräver fullt affärsunderlag (bl.a. belagd efterfrågan) innan "
                      "ett idékort skapas, trots ditt beslut 28/11 att kundbevis inte ska krävas för att bygga. Hur går "
                      "vi vidare?", beslut)
        self.assertIn('"jag anser dock inte att det skall krävas bevis innan produkten eller tjänsten är byggd på att '
                      'det finns kunder"', beslut)
        self.assertIn("*Claudes tolkning:*", beslut)

    def test_386(self):
        topp = self.agar[:self.agar.index("## 30/11 2026")]
        self.assertIn('"Rätta Zeus, kör om G0 (Recommended)"', topp)
        self.assertIn('"kör alla tre förslagen"', topp)
        self.assertIn("*Claudes tolkning:*", topp)


if __name__ == "__main__":
    unittest.main()
