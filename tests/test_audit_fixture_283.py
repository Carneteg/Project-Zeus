"""Bind the audit fix to its real four-case test and the existing deployment gates."""
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from scripts import zeus_drift_godkand as drift

ROOT = Path(__file__).resolve().parents[1]
MIGRATION = Path('supabase/migrations/283_audit_kallidentitet.sql')

class Deployment283(unittest.TestCase):
    def test_installer_selects_real_original_test_and_194_dependency(self):
        sql = (ROOT / MIGRATION).read_text(encoding='utf-8')
        self.assertEqual(drift.sjalvtester(sql), ['zeus_selftest_roadmap_audit'])
        self.assertEqual(drift.forutsattningar('283', sql, {}), ['194'])
        self.assertEqual(drift.transaktionskontroll(sql), [])

    def test_missing_or_changed_approval_stops(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / MIGRATION
            target.parent.mkdir(parents=True)
            shutil.copyfile(ROOT / MIGRATION, target)
            ja = target.parent / 'DRIFT_JA.json'
            ja.write_text(json.dumps({'migrationer': {}}), encoding='utf-8')
            status = {'i_drift': ['194'], 'ej_i_drift': ['283']}
            with self.assertRaisesRegex(drift.Stopp, 'Tobias ja saknas'):
                drift.forbered(['283'], status, root)
            ja.write_text(json.dumps({'migrationer': {'283': {
                'datum': '2026-11-10', 'citat': 'Enbart lokal unittest-attrapp',
                'sql_sha256': hashlib.sha256(target.read_bytes()).hexdigest(),
            }}}), encoding='utf-8')
            self.assertEqual(drift.forbered(['283'], status, root)[0]['sjalvtester'], ['zeus_selftest_roadmap_audit'])
            target.write_text(target.read_text(encoding='utf-8') + '\n-- changed\n', encoding='utf-8')
            with self.assertRaisesRegex(drift.Stopp, 'SQL skiljer sig'):
                drift.forbered(['283'], status, root)
