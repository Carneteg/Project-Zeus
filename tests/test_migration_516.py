"""M3:s ordning och versionsbindning. Beteendeprovet går genom uppdragskön i X7."""
import hashlib
from pathlib import Path
import unittest

from scripts import migrationsstatus
from tests.db import x7_lage

ROOT = Path(__file__).resolve().parents[1]


class Planeringsrad516(unittest.TestCase):
    def test_x7(self):
        order = [Path(p).name[:3] for p in x7_lage.ordning(str(ROOT))]
        for dep in ('506', '510'):
            self.assertLess(order.index(dep), order.index('516'))
        script = (ROOT / 'tests/db/incidentprov_907.sh').read_text()
        self.assertIn('*/516_*)', script)
        self.assertLess(script.index('natt_506.sql'), script.index('planeringsrad_516.sql'))

    def test_filer(self):
        text = migrationsstatus.las()['driftordning']['516']
        if text.startswith('Ej i drift.'):
            for folder in ('migrations', 'rollback'):
                file = ROOT / 'supabase' / folder / '516_planeringsrad.sql'
                self.assertIn(hashlib.sha256(file.read_bytes()).hexdigest(), text)
