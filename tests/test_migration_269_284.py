"""269 lägger in 284:s tillägg i zeus_utredning_starta när 284 redan är installerad.

Ankarraden och tilläggstexten i 269 måste vara byte för byte lika med 284:s, annars
hittar 284 inte sitt eget tillägg (dubbelinläggning) eller 269 lägger in en avvikande text.
"""
import json
import re
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import zeus_drift_godkand as z  # noqa: E402

MIG = Path(__file__).resolve().parent.parent / "supabase" / "migrations"
ROLLBACK = MIG.parent / "rollback" / "269_utredning_till_beslut.sql"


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

    def test_rollback_lagger_tillagget_dynamiskt(self):
        rb = ROLLBACK.read_text(encoding="utf-8")
        self.assertEqual(_block(rb, "ankare"), _block(self.m284, "ankare"))
        self.assertEqual(_block(rb, "tillagg"), _block(self.m284, "tillagg"))
        # Tillägget finns bara i blocket, aldrig hårdkodat i den återställda starta (Gemini på #786).
        self.assertEqual(rb.count("if zeus_utredning_undantagen(a.kalla) then"), 1)
        self.assertIn("to_regprocedure('zeus_utredning_undantagen(text)') is null", rb)
        self.assertLess(rb.index("FUNCTION public.zeus_utredning_starta("), rb.index("do $tillagg269_ater$"))

    def test_driftflodet_hittar_269s_sjalvtest(self):
        """Codex på #786: driftflödet kör bara självtester som filen själv skapar. Utan ett eget stoppar forbered."""
        self.assertEqual(z.sjalvtester(self.m269), ["zeus_selftest_utredning_till_beslut_269"])
        status = json.loads((MIG / "STATUS.json").read_text(encoding="utf-8"))
        # Provet gäller planen före installationen: efter kvittot står 269 under i_drift, och forbered vägrar då
        # (med rätta) att planera den igen. Statusen återställs till läget före drift.
        status["i_drift"] = [n for n in status.get("i_drift") or [] if n != "269"]
        if "269" not in (status.get("ej_i_drift") or []):
            status["ej_i_drift"] = list(status.get("ej_i_drift") or []) + ["269"]
        with mock.patch.object(z, "las_drift_ja", lambda rot=None: {"269": '2026-11-13: "prov"'}):
            plan = z.forbered(["269"], status)
        self.assertEqual(plan[0]["sjalvtester"], ["zeus_selftest_utredning_till_beslut_269"])
        rb = ROLLBACK.read_text(encoding="utf-8")
        self.assertIn("drop function if exists zeus_selftest_utredning_till_beslut_269();", rb)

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
