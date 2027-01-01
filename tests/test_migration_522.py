"""522 kräver ett eget driftbeslut och provas på den ordnade basen."""
import hashlib
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Budgetvakt522(unittest.TestCase):
    def test_registrering_och_korvag(self):
        path = ROOT / 'supabase/migrations/vantar/522.json'
        if path.exists():
            text = json.loads(path.read_text(encoding='utf-8'))['driftordning']
            for folder in ('migrations', 'rollback'):
                file = ROOT / 'supabase' / folder / '522_budgetvakt.sql'
                self.assertIn(hashlib.sha256(file.read_bytes()).hexdigest(), text)
        self.assertIn('budgetvakt_522.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))
