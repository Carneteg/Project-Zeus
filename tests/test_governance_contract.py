import json
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
CONTRACT = ROOT / "contracts" / "zeus" / "governance.v1.json"


class GovernanceContractTests(unittest.TestCase):
    def test_required_invariants(self):
        value = json.loads(CONTRACT.read_text(encoding="utf-8"))
        self.assertEqual(value["schema_version"], 1)
        self.assertEqual(value["governance_version"], "zeus-governance-v1")
        self.assertEqual(value["execution"], {
            "cloud_only": True,
            "local_worker_allowed": False,
            "production_verification_required": True,
        })
        self.assertTrue(value["projects"]["isolation_required"])
        self.assertTrue(value["projects"]["cross_project_context_forbidden"])
        self.assertTrue(value["projects"]["supplements_may_only_strengthen"])
        self.assertEqual(value["attempts"]["task_total_maximum"], 2)
        self.assertEqual(value["attempts"]["provider_calls_per_request_maximum"], 2)
        self.assertEqual(value["attempts"]["quality_revision_maximum"], 2)
        self.assertEqual(value["attempts"]["after_maximum"], "escalate")
        self.assertTrue(value["budget"]["no_margin_stacking"])
        self.assertTrue(value["budget"]["explicit_caps_are_absolute"])
        self.assertTrue(value["budget"]["purchases_remain_strict"])
        self.assertTrue(value["budget"]["completion_margin_only_for_active_tasks"])
        self.assertTrue(value["budget"]["no_new_task_after_soft_limit"])
        self.assertTrue(value["budget"]["no_quality_loop_in_margin"])
        self.assertEqual(value["budget"]["task_completion_margin"], 5)
        self.assertEqual(value["budget"]["global_shared_emergency_margin"], 25)
        self.assertEqual(value["models"]["violation_prefix"], "[GOVERNANCE_FLAG]")


if __name__ == "__main__":
    unittest.main()
