"""Versionsbindning och gränsen mellan 518 och 510."""
import hashlib
from pathlib import Path
import unittest

from scripts import migrationsstatus

ROOT = Path(__file__).resolve().parents[1]


class Insamling518(unittest.TestCase):
    def test_filer(self):
        text = migrationsstatus.las()['driftordning']['518']
        if text.startswith('Ej i drift.'):
            for folder in ('migrations', 'rollback'):
                file = ROOT / 'supabase' / folder / '518_insamling.sql'
                self.assertIn(hashlib.sha256(file.read_bytes()).hexdigest(), text)

    def test_bank(self):
        sql = (ROOT / 'supabase/migrations/518_insamling.sql').read_text().lower()
        self.assertIn('public.zeus_lardom_registrera_510(new.id)', sql)
        self.assertIn('public.zeus_lardom_aterkalla_510(old.id)', sql)
        self.assertNotIn('zeus_lardom_belagg_510', sql)
        self.assertNotIn('security definer', sql)
        self.assertNotIn('sqlerrm', sql)
