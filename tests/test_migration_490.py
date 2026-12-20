"""Den körbara regressionen ligger i det driftlika X7-provet."""
import hashlib
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Sandlada490(unittest.TestCase):
    def test_patch_och_aterstallning(self):
        bas = ROOT / 'supabase/migrations'
        body = (bas / '475_leveranskvittens.sql').read_text().split(
            'create function public.zeus_leveranssvep_475(')[1].split('$$')[1]
        ursprung = body
        for katalog in ('migrations', 'rollback'):
            sql = (ROOT / 'supabase' / katalog / '490_sandlada.sql').read_text()
            self.assertIn(hashlib.md5(body.encode()).hexdigest(), sql)
            fore, efter = sql.split('$fore$')[1], sql.split('$efter$')[1]
            self.assertEqual(body.count(fore), 1)
            body = body.replace(fore, efter)
            if katalog == 'migrations':
                self.assertIn('if a.project_id = public.zeus_rokprov_projekt() then', body)
                self.assertNotIn('exception when', body.lower())
        self.assertEqual(body, ursprung)

    def test_x7(self):
        db = ROOT / 'tests/db'
        self.assertIn('sandlada_490.sql', (db / 'incidentprov_907.sh').read_text())
        prov = (db / 'sandlada_490.sql').read_text()
        self.assertIn('269: ägarfrågan kunde inte verifieras', prov)
        self.assertIn('rollback/490_sandlada.sql', prov)
