"""Pröva filkraven i driftens förberedelse oberoende av Tobias versionsbundna ja."""
import hashlib
import unittest

from scripts import zeus_drift_godkand as drift


class Nattserien(unittest.TestCase):
    def test_forbered_filkrav(self):
        status = drift.migrationsstatus.las(drift.ROOT)
        fore = set(status["i_drift"])
        for nr in drift.las_nummer("447,460,461,462,463,464"):
            with self.subTest(nr=nr):
                fil = drift.migrationsfil(nr)
                sql = fil.read_text(encoding="utf-8")
                self.assertNotIn(chr(0), sql)
                self.assertFalse(drift.transaktionskontroll(sql))
                paket = drift.driftpaket(nr, hashlib.sha256(fil.read_bytes()).hexdigest(), drift.ROOT)
                krav = set(drift.forutsattningar(nr, sql, status)) | set(paket.get("kraver", []))
                self.assertFalse(krav - fore)
                tester = drift.sjalvtester(sql)
                if nr == "447":
                    self.assertTrue(tester)
                else:
                    self.assertEqual(tester, [f"zeus_selftest_{fil.stem[4:]}_{nr}"])
                    rollback = drift.ROOT / "supabase/rollback" / fil.name
                    self.assertIn(hashlib.sha256(rollback.read_bytes()).hexdigest(),
                                  status["driftordning"][nr])
                fore.add(nr)
