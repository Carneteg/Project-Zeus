"""357:s källkontroll ska godta vyernas ACL både i PG16 (CI) och i PG17 (drift, med MAINTAIN 'm') och inget annat."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
M357 = ROOT / 'supabase/migrations/357_fasgrind_agaren_avgor.sql'
A357 = ROOT / 'supabase/rollback/357_fasgrind_agaren_avgor.sql'
PG16 = '{postgres=arwdDxt/postgres,service_role=arwdDxt/postgres,authenticated=r/postgres}'
PG17 = '{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}'


class Acl357Pg17(unittest.TestCase):
    def test_kallkontrollen_godtar_pg16_och_pg17_och_inget_annat(self):
        sql = M357.read_text(encoding='utf-8')
        jamforelser = re.findall(r"relacl::text\s*(=|in)\s*(\([^)]*\)|'[^']*')", sql)
        self.assertEqual(len(jamforelser), 1, jamforelser)
        op, varden = jamforelser[0]
        self.assertEqual(op, 'in')
        self.assertEqual(sorted(re.findall(r"'([^']*)'", varden)), sorted([PG16, PG17]))

    def test_aterstallningen_jamfor_ingen_tabell_acl(self):
        self.assertNotIn('relacl', A357.read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
