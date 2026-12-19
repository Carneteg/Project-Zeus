"""486 must preserve the newer proposal contract when commercial guidance is added."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/486_kommersiell_analys.sql').read_text(encoding='utf-8')
SOURCES = json.loads((ROOT / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))


class Produktforslag486(unittest.TestCase):
    def test_known_sources_are_accepted_and_roundtrip_exactly(self):
        anchor, replacement = re.search(
            r'replace\(ursprung, \$fore486\$(.*?)\$fore486\$, \$efter486\$(.*?)\$efter486\$',
            MIG, re.S).groups()
        for version, before in SOURCES.items():
            with self.subTest(version=version):
                self.assertIn(hashlib.md5(before.encode()).hexdigest(), MIG)
                self.assertEqual(before.count(anchor), 1)
                after = before.replace(anchor, replacement)
                self.assertIn(hashlib.md5(after.encode()).hexdigest(), ATER)
                self.assertEqual(after.replace(replacement, anchor), before)
                self.assertEqual(after.split('{"forslag":')[1], before.split('{"forslag":')[1])
                if version in ('466', '485'):
                    self.assertIn('Varje alternativ har skillnad', after)
                    self.assertIn('minst ett om användarnytta', after)
                if version == '485':
                    self.assertIn('skriv kalla "overifierad"', after)
                    self.assertIn('Hitta aldrig på en adress', after)

    def test_452_fixture_matches_the_repository(self):
        source = (ROOT / 'supabase/migrations/452_rolltexter.sql').read_text(encoding='utf-8')
        body = source.split('create or replace function public.zeus_produktforslag_rollpaket_433()')[1].split('$$')[1]
        self.assertEqual(SOURCES['452'], body)

    def test_no_permission_or_data_changes(self):
        self.assertIn('pg_get_functiondef', MIG)
        self.assertIn('not in (', MIG)
        self.assertIn('träffar inte exakt en gång', MIG)
        for text in (MIG, ATER):
            code = re.sub(r'--[^\n]*', '', text).lower()
            self.assertNotRegex(code, r'\b(grant|revoke|insert|delete|update|alter|drop|truncate)\b')

    def test_postgres_probe_is_in_the_required_chain(self):
        script = (ROOT / 'tests/db/selftest.sh').read_text(encoding='utf-8')
        self.assertIn('rolltexter_452.sh', script)
        grouped = (ROOT / 'tests/db/rolltexter_452.sh').read_text(encoding='utf-8')
        self.assertIn('kommersiell_rolltext_486.py', grouped)


if __name__ == '__main__':
    unittest.main()
