"""Kapacitetsregistrets bevis med prefixet privat: finns i Carneteg/Zeus-private (Tobias 2026-12-10).

tests/test_styrdokument.py prövar resten av registret i Kontrakt. Körs bara i zeus-privat-prov (se zeus_privat.py)."""
import re
import unittest

import zeus_privat


class Kapacitetsbevis(unittest.TestCase):
    def test_privata_bevis_finns(self):
        text = (zeus_privat.ROOT / "docs/KAPACITETSREGISTER.md").read_text(encoding="utf-8")
        refs = sorted(set(re.findall(r"`privat:([^`]+)`", text)))
        self.assertTrue(refs, "registret har inga privata bevis; ta då bort det här provet")
        rot = zeus_privat.rot()
        for ref in refs:
            self.assertTrue((rot / ref).is_file(), f"privat:{ref} finns inte i {zeus_privat.REPO}")


if __name__ == "__main__":
    unittest.main()
