"""Exercise the actual Edge adapter offline with synthetic credentials only."""
from pathlib import Path
import subprocess
import unittest
ROOT=Path(__file__).resolve().parents[1]
class EdgeBudget(unittest.TestCase):
 def test_actual_edge_handler(self):
  subprocess.run(['node','--test','tests/extern-budget-edge.test.mjs'],cwd=ROOT,check=True,capture_output=True,text=True)
