"""The offline Kimi analysis plan builds requests the existing växel contract accepts.
Moved from cloud/test_kimi_analysis.py: jsonschema is installed in the Kontrakt job, not in preflight."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from cloud.kimi_analysis import Context, Plan, vaxel_request  # noqa: E402

P = "11111111-1111-4111-8111-111111111111"
T = "22222222-2222-4222-8222-222222222222"


class KimiAnalysisContract(unittest.TestCase):
    def test_every_request_matches_the_vaxel_request_schema(self):
        import jsonschema
        schema = json.loads((ROOT / "contracts/vaxel/request.schema.json").read_text())
        plan = Plan(P, T, Context(P, T, "Only project A evidence"))
        for role in plan.roles:
            for attempt in (1, 2):
                jsonschema.validate(vaxel_request(plan, role, attempt), schema)


if __name__ == "__main__":
    unittest.main()
