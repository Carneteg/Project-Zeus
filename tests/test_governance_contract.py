import base64
import hashlib
import json
import re
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
CONTRACT = ROOT / "contracts" / "zeus" / "governance.v1.json"
VAXEL = ROOT / "supabase" / "functions" / "vaxel" / "core.ts"
KAIN_VAXEL = ROOT / "cloud" / "kain" / "vaxel_runner.py"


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


    def test_runtime_embeddings_are_exact_contract_bytes(self):
        raw = CONTRACT.read_bytes()
        expected_sha = hashlib.sha256(raw).hexdigest()
        expected_b64 = base64.b64encode(raw).decode("ascii")
        for path in (VAXEL,):
            source = path.read_text(encoding="utf-8")
            sha = re.search(r'GOVERNANCE_SHA256 = "([0-9a-f]{64})"', source)
            payload = re.search(r'GOVERNANCE_CONTRACT_B64 = "([A-Za-z0-9+/=]+)"', source)
            self.assertIsNotNone(sha, path)
            self.assertIsNotNone(payload, path)
            self.assertEqual(sha.group(1), expected_sha, path)
            self.assertEqual(payload.group(1), expected_b64, path)
            self.assertEqual(base64.b64decode(payload.group(1)), raw, path)

    def test_kain_uses_the_openclaw_free_vaxel_path(self):
        source = KAIN_VAXEL.read_text(encoding="utf-8")
        self.assertIn("class VaxelClient", source)
        self.assertIn("kain-vaxel-runner-v1", source)
        self.assertNotIn("OPENCLAW_PATH", source)
        self.assertNotIn("--message-file", source)

    def test_unenforced_gates_are_explicit(self):
        value = json.loads(CONTRACT.read_text(encoding="utf-8"))
        self.assertFalse(value["budget"]["runtime_margin_enforcement_active"])
        self.assertFalse(value["projects"]["prompt_context_provenance_gate_active"])
        self.assertFalse(value["models"]["kain_database_attestation_active"])
        self.assertFalse(value["models"]["kain_pinned_system_governance_active"])
        self.assertTrue(value["scope"]["direct_provider_calls_in_scope_forbidden"])


if __name__ == "__main__":
    unittest.main()
