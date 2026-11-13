"""269 lägger in 284:s tillägg i zeus_utredning_starta när 284 redan är installerad.

Ankarraden och tilläggstexten i 269 måste vara byte för byte lika med 284:s, annars
hittar 284 inte sitt eget tillägg (dubbelinläggning) eller 269 lägger in en avvikande text.
"""
import re
import unittest
from pathlib import Path

MIG = Path(__file__).resolve().parent.parent / "supabase" / "migrations"


def _block(text: str, tag: str) -> str:
    m = re.findall(r"\$" + tag + r"\$(.*?)\$" + tag + r"\$", text, flags=re.S)
    if len(m) != 1:
        raise AssertionError(f"${tag}$ finns {len(m)} gånger")
    return m[0]


class Migration269Och284(unittest.TestCase):
    def setUp(self):
        self.m269 = (MIG / "269_utredning_till_beslut.sql").read_text(encoding="utf-8")
        self.m284 = (MIG / "284_larm_utreds_inte_automatiskt.sql").read_text(encoding="utf-8")

    def test_ankare_lika(self):
        self.assertEqual(_block(self.m269, "ankare"), _block(self.m284, "ankare"))

    def test_tillagg_lika(self):
        self.assertEqual(_block(self.m269, "tillagg"), _block(self.m284, "tillagg"))

    def test_ingen_vagran_mot_284(self):
        self.assertNotIn("$kraver284$", self.m269)
        self.assertIn("to_regprocedure('zeus_utredning_undantagen(text)') is null", self.m269)

    def test_tillagget_efter_starta_och_fore_svep(self):
        starta = self.m269.index("FUNCTION public.zeus_utredning_starta(")
        tillagg = self.m269.index("do $tillagg269$")
        svep = self.m269.index("FUNCTION public.zeus_utredning_svep(")
        self.assertLess(starta, tillagg)
        self.assertLess(tillagg, svep)


if __name__ == "__main__":
    unittest.main()
