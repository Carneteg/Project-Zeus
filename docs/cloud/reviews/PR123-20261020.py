#!/usr/bin/env python3
"""Offline counterexamples for PR123 d311df3; NOT tests of a built 143 runtime.

Run against the reviewed source snapshot (main502dfbe plus that spec):
  python3 docs/cloud/reviews/PR123-20261020.py --root /path/to/snapshot
PASS means the pinned proposal/source mismatch was reproduced, not fixed.
Only stdlib, no database, network, model or external effects.
"""
import argparse
import hashlib
from pathlib import Path
import unittest

ROOT = None
SOURCES = {
    'docs/TILLAGG-KONTRAKT.md': '391c6354e53524b23bd2eae15a57d0b6deaf068d',
    'supabase/migrations/133_projekt_budget_forlopp.sql': '07b30ef30b296400274b08ae305385f8c32c92c9',
    'supabase/migrations/140_projekt_produktkrav.sql': 'e49509ae15676e9038274f55f196dffc2fe47153',
}


def read_pinned(path):
    data = (ROOT / path).read_bytes()
    blob = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
    if blob != SOURCES[path]:
        raise AssertionError(f'Wrong source snapshot: {path}; need the reviewed Git blob')
    return data.decode('utf-8')


def proposed_verified(delivered_version, addition_version):
    # Section7.4; other conditions (approved review, commit) are TRUE in witnesses.
    return delivered_version >= addition_version


class ProposalCounterexamples(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.spec = read_pinned('docs/TILLAGG-KONTRAKT.md')
        cls.sql140 = read_pinned('supabase/migrations/140_projekt_produktkrav.sql')
        cls.sql133 = read_pinned('supabase/migrations/133_projekt_budget_forlopp.sql')

    def test_01_later_replacement_is_not_proof_of_addition(self):
        self.assertIn('kravversion >= tillägg.kravversion', self.spec)
        self.assertIn('values (p_projekt, v_version, p_bestallda,', self.sql140)
        a, b = 'Visa lokala nyheter', 'Leverera nyheter via RSS'
        versions = {1: [a], 2: [a, b], 3: [a]}
        # 140 accepts complete lists, not previous-list + append only.
        self.assertTrue(proposed_verified(3, 2))
        self.assertNotIn(b, versions[3])

    def test_02_cumulative_later_version_is_positive_control(self):
        a, b, c = 'Visa lokala nyheter', 'Leverera nyheter via RSS', 'Visa ljudets längd'
        versions = {1: [a], 2: [a, b], 3: [a, b, c]}
        self.assertTrue(proposed_verified(3, 2))
        self.assertIn(b, versions[3])
        self.assertFalse(proposed_verified(1, 2))

    def test_03_pending_count_hides_unfulfilled_replacement(self):
        self.assertIn('är större än `levererad_kravversion`', self.spec)
        addition_version, delivered_version = 2, 3
        still_unfulfilled = True  # witness from test01, B absent in delivered v3.
        pending = sum(v > delivered_version for v in [addition_version])
        self.assertTrue(still_unfulfilled)
        self.assertEqual(pending, 0)

    def test_04_existing_build_gate_blocks_completed_project(self):
        start = self.sql133.index('create or replace function zeus_projekt_uppdrag(')
        end = self.sql133.index('end $$;', start)
        body = self.sql133[start:end]
        self.assertIn("(p_typ = 'bygg' and b.status = 'klar')", body)
        self.assertIn('Nästa dispatch skapar en ny utvecklingsomgång', self.spec)
        # Direct Boolean witness for the actual SQL early-return predicate.
        denied = lambda typ, status: ((typ == 'bygg' and status == 'klar')
                                     or (typ == 'marknad' and status != 'klar')
                                     or (typ == 'komponent' and status == 'vantar'))
        self.assertTrue(denied('bygg', 'klar'))
        self.assertFalse(denied('bygg', 'byggs'))
        self.assertFalse(denied('marknad', 'klar'))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', required=True, type=Path)
    args = parser.parse_args()
    ROOT = args.root.resolve()
    unittest.main(argv=['PR123-counterexamples'], verbosity=2)
