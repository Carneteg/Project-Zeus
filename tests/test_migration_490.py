"""The behavioral witness is the isolated PostgreSQL suite, never a live grant."""
from pathlib import Path
import json,unittest
ROOT=Path(__file__).resolve().parents[1]
class Month490(unittest.TestCase):
 def test_probe_is_in_required_chain(self):
  s=(ROOT/'tests/db/selftest.sh').read_text()
  self.assertIn('490:3',s)
  self.assertIn('sh "$DIR/extern_manadsbudget_490.sh"',s)
 def test_no_fake_deployment_or_auto_renewal(self):
  p=json.loads((ROOT/'supabase/migrations/vantar/490.json').read_text())
  self.assertTrue(p['driftordning'].startswith('Ej i drift.'))
  self.assertIn('Ingen automatisk förnyelse',p['driftordning'])
 def test_rollback_restores_exact_original_status(self):
  m=(ROOT/'supabase/migrations/488_extern_provbudget.sql').read_text()
  original=m[m.index('create function public.zeus_extern_budget_status_488'):m.index('create function public.zeus_extern_anrop_reservera_488')].replace('create function','create or replace function',1)
  self.assertIn(original,(ROOT/'supabase/rollback/490_extern_manadsbudget.sql').read_text())
