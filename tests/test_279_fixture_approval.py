"""A changed fixture migration must not inherit approval for different SQL."""
import hashlib
import json
from pathlib import Path
import unittest

from scripts import zeus_drift_godkand as drift

ROOT = Path(__file__).resolve().parents[1]


class FixtureApproval279(unittest.TestCase):
    def test_exported_recovery_is_bound_to_production_database_and_valid_commit(self):
        manifest = json.loads((ROOT / 'scripts/driftpaket/699-recovery.json').read_text(encoding='utf-8'))
        self.assertRegex(manifest['candidate_head'], r'^[0-9a-f]{40}$')
        for number in ('279', '280', '281'):
            with self.subTest(number=number):
                artifact = ROOT / manifest['steps'][number]['file']
                text = artifact.read_text(encoding='utf-8')
                self.assertNotIn('zeus_recovery279', text)
                self.assertEqual(text.count('"database": "postgres"'), 2)
                self.assertEqual(hashlib.sha256(artifact.read_bytes()).hexdigest(),
                                 manifest['steps'][number]['sha256'])

    def test_new_bytes_have_only_a_pending_version_bound_proposal(self):
        approvals = json.loads((ROOT / 'supabase/migrations/DRIFT_JA.json').read_text(encoding='utf-8'))
        package = json.loads((ROOT / 'scripts/driftpaket/699.json').read_text(encoding='utf-8'))['migrationer']
        for number in ('279', '280'):
            with self.subTest(number=number):
                source = next((ROOT / 'supabase/migrations').glob(number + '_*.sql'))
                digest = hashlib.sha256(source.read_bytes()).hexdigest()
                self.assertEqual(package[number]['sql_sha256'], digest)
                proposal = approvals['foreslag_drift_ja'][number]
                self.assertFalse(proposal['godkand'])
                self.assertEqual(proposal['sql_sha256'], digest)
                self.assertNotEqual(proposal['ersatter_sql_sha256'], digest)
                self.assertEqual(approvals['ersatta_godkannanden'][number]['sql_sha256'],
                                 proposal['ersatter_sql_sha256'])
                self.assertNotIn(number, drift.las_drift_ja())
                with self.assertRaisesRegex(drift.Stopp, 'står inte i supabase/migrations/DRIFT_JA'):
                    drift.forbered([number])


if __name__ == '__main__':
    unittest.main()
