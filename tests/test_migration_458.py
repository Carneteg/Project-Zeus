"""Läs endast SQL. Fånga fel bas, återställning, rollgräns och saknade beviskrav."""
from hashlib import md5
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / 'supabase'
FN = 'create or replace function public.zeus_produktforslag_rollpaket_433()'


def source(nr, folder='migrations'):
    return next((ROOT / folder).glob(f'{nr}_*.sql')).read_text()


def body(s):
    return s.split(FN)[1].split('$$')[1]


class Produktforslag458(unittest.TestCase):
    def test_bas_och_aterstallning(self):
        fore, efter, ater = source(452), source(458), source(458, 'rollback')
        self.assertEqual(body(ater), body(fore))
        for a, b in ((fore, efter), (efter, ater)):
            self.assertIn("is distinct from '" + md5(body(a).encode()).hexdigest() + "'", b)
            self.assertEqual(b.count(FN), 1)
            self.assertNotRegex(b.lower(), r'\b(grant|revoke|insert|delete|update|alter)\b')

    def test_uppdrag_och_format(self):
        s = body(source(458))
        text = ''.join(re.findall(r"'([^']*)'", s))
        self.assertTrue(10 <= len(text) <= 6000)
        self.assertEqual(s.split('{"forslag":')[1], body(source(452)).split('{"forslag":')[1])
        for krav in ('första segment', 'test av efterfrågan', 'betalningsvilja', 'testköp',
                     'genomförandehinder', 'hel mätperiod', 'Ingen kontakt'):
            self.assertIn(krav, text)
