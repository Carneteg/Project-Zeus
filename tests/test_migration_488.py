"""488: actual SQL behavior belongs to the mandatory isolated PG16 probe."""
from pathlib import Path
import json
import unittest
ROOT=Path(__file__).resolve().parents[1]
class Budget488(unittest.TestCase):
 def test_frozen_sources_are_bound(self):
  import hashlib
  m=(ROOT/'supabase/migrations/488_extern_provbudget.sql').read_text()
  for f in json.loads((ROOT/'tests/fixtures/budget_488.json').read_text()):
   self.assertIn(hashlib.md5(f['prosrc'].encode()).hexdigest(),m)
 def test_required_probe_and_edge_configuration(self):
  s=(ROOT/'tests/db/selftest.sh').read_text();self.assertIn('488:3',s);self.assertIn('sh "$DIR/extern_provbudget_488.sh"',s)
  self.assertIn('[functions.kommunradar-budget]\nverify_jwt = false',(ROOT/'supabase/config.toml').read_text())
  self.assertTrue((ROOT/'tests/test_extern_budget_edge.py').exists())
 def test_pending_has_no_fake_deployment(self):
  p=json.loads((ROOT/'supabase/migrations/vantar/488.json').read_text());self.assertTrue(p['driftordning'].startswith('Ej i drift.'))
