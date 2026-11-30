"""Varje zeus_selftest_* som returnerar en tabell har kolumnen test först.

Driftflödet (scripts/zeus_drift_godkand.py, sjalvtest_block) läser självtestets rader som
test, ok. 382 döpte kolumnen till del, och torrkörningen i drift stoppade först där
(run 46430161273, 2026-11-30). Det här provet fångar felet innan det når drift.
"""
import glob
import os
import re
import unittest

ROT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SJALVTEST = re.compile(
    r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?(zeus_selftest_[a-z0-9_]+)\s*\(\s*\)\s*returns\s+(.*?)\s+(?:language|as|security|set|stable|volatile)\b",
    re.I | re.S)
# 037 är i drift sedan länge och körs inte av driftflödet (ingen post i DRIFT_JA.json).
UNDANTAG = {"037_rattigheter_vaxel.sql"}


class SjalvtestKolumn(unittest.TestCase):
    def test_forsta_kolumnen_heter_test(self):
        fel = []
        filer = sorted(glob.glob(os.path.join(ROT, "supabase", "migrations", "*.sql")))
        self.assertTrue(filer)
        for f in filer:
            namn = os.path.basename(f)
            if namn in UNDANTAG:
                continue
            with open(f, encoding="utf-8") as fh:
                text = fh.read()
            for m in SJALVTEST.finditer(text):
                kol = re.match(r"table\s*\(\s*([a-z_]+)", m.group(2), re.I)
                if not kol or kol.group(1).lower() != "test":
                    fel.append("%s: %s returnerar %s" % (namn, m.group(1), m.group(2)[:60]))
        self.assertEqual(fel, [], "självtest utan kolumnen test först:\n" + "\n".join(fel))

    def test_382_ar_med(self):
        with open(os.path.join(ROT, "supabase", "migrations", "382_planverifiering.sql"), encoding="utf-8") as fh:
            self.assertTrue(any(m.group(1) == "zeus_selftest_planverifiering_382" for m in SJALVTEST.finditer(fh.read())))


if __name__ == "__main__":
    unittest.main()
