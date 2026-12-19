"""487: preserve raw values and permissions while splitting traffic and receipts."""
import hashlib
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/487_besok_utan_prov.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/487_besok_utan_prov.sql').read_text(encoding='utf-8')


def body(source):
    if '$kalla487$' in source:
        return source.split('$kalla487$', 2)[1]
    return source.split('AS $$', 1)[1].split('end $$;', 1)[0] + 'end '


class Rapport487(unittest.TestCase):
    def test_exact_sources_and_rollback(self):
        source = (ROOT / 'supabase/migrations/145_nightly_selftests.sql').read_text(encoding='utf-8')
        source = source.split('CREATE OR REPLACE FUNCTION public.zeus_projektrapport_skriv', 1)[1]
        original = body(source)
        self.assertIn(hashlib.md5(original.encode()).hexdigest(), MIG)
        self.assertIn(hashlib.md5(body(MIG).encode()).hexdigest(), ATER)
        self.assertEqual(body(ATER), original)

    def test_public_objects_precede_temporary_schema(self):
        # Explicit pg_temp last prevents temporary relations from shadowing public objects.
        # Preserve owner/ACL and harden only the locked search_path.
        for sql in (MIG, ATER):
            self.assertIn('pg_get_functiondef(oid), prosrc', sql)
            self.assertIn('cardinality(string_to_array(ursprung, kalla)) <> 2', sql)
            self.assertIn('execute replace(ursprung, kalla, $kalla487$', sql)
        baseline = (ROOT / 'supabase/migrations/145_nightly_selftests.sql').read_text(encoding='utf-8')
        self.assertIn("SET search_path TO 'public'", baseline)
        self.assertIn("$efter487$SET search_path TO 'public', 'pg_temp'\n$efter487$", MIG)
        self.assertIn("$efter487$SET search_path TO 'public'\n$efter487$", ATER)
        self.assertNotRegex(MIG.lower(), r'\b(grant|revoke|alter table|delete from|truncate)\b')

    def test_partition_and_deterministic_sources(self):
        self.assertIn('k.project_id = x.project_id and k.besok_id = x.id', MIG)
        self.assertIn('where not kvitto and markor', MIG)
        self.assertIn('where not kvitto and not markor', MIG)
        self.assertIn('order by value::int desc, key asc', MIG)
        self.assertIn("source ~ '^stripe:cs_test_'", MIG)

    def test_db_probe_is_required(self):
        script = (ROOT / 'tests/db/selftest.sh').read_text(encoding='utf-8')
        self.assertIn('487:2', script)
        self.assertIn('if hoppa 487; then :; elif ! sh "$DIR/kommersiell_rapport_487.sh"', script)
        fixture = (ROOT / 'tests/db/kommersiell_analys.sql').read_text(encoding='utf-8')
        self.assertNotIn('458_kommersiell_analys', fixture)
        self.assertNotIn('486_kommersiell_analys', fixture)


if __name__ == '__main__':
    unittest.main()
