"""Veckosiffran för Claude-ingrepp (docs/zeus/CLAUDE-INGREPP.md): loggen har rätt form och skriptet räknar per vecka."""
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import claude_ingrepp as ci  # noqa: E402


class ClaudeIngrepp(unittest.TestCase):
    def test_loggen_har_ratt_form(self):
        rader = ci.las()
        self.assertGreaterEqual(len(rader), 5)
        self.assertEqual([r["datum"] for r in rader], sorted(r["datum"] for r in rader))

    def test_vecka_ar_iso_i_svensk_kalender(self):
        self.assertEqual(ci.vecka("2026-12-07"), "2026-W50")
        self.assertEqual(ci.vecka("2026-12-08"), "2026-W50")
        self.assertEqual(ci.vecka("2026-12-06"), "2026-W49")

    def test_per_vecka(self):
        v = ci.per_vecka([
            {"datum": "2026-12-08", "part": "claude", "projekt": "Vatten", "orsak": "kvot", "typ": "rattning_kod", "vad": "x" * 3, "bevis": "PR #1"},
            {"datum": "2026-12-09", "part": "codex", "projekt": "Pant", "orsak": "kvot", "typ": "omstart", "vad": "y" * 3, "bevis": "PR #2"},
        ])
        self.assertEqual(v["2026-W50"]["totalt"], 2)
        self.assertEqual(v["2026-W50"]["orsak"]["kvot"], 2)

    def test_fel_form_fangas(self):
        with tempfile.TemporaryDirectory() as d:
            fil = Path(d) / "logg.json"
            fil.write_text(json.dumps({"ingrepp": [{"datum": "8 dec", "part": "tobias", "projekt": "", "orsak": "x",
                                                     "typ": "y", "vad": "z", "bevis": "", "extra": 1}]}), encoding="utf-8")
            with self.assertRaises(ValueError) as e:
                ci.las(fil)
            for ord_ in ("datum", "part", "typ", "orsak", "okända fält", "projekt är tom"):
                self.assertIn(ord_, str(e.exception))
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(ci.main(["--fil", str(fil)]), 1)

    def test_skriptet_skriver_veckan(self):
        ut = io.StringIO()
        with contextlib.redirect_stdout(ut):
            self.assertEqual(ci.main(["--vecka", "2026-W01"]), 0)
        self.assertEqual(ut.getvalue().strip(), "2026-W01: 0 ingrepp (mål 0)")


if __name__ == "__main__":
    unittest.main()
