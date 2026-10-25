from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from cloud.kain.kimi_swarm_contract import sha256_json, validate_payload
from cloud.kain.kimi_swarm_runner import _reply_text, main, run


def payload() -> dict:
    return {
        "contract_version": 1,
        "kind": "kimi_swarm",
        "goal": "Granska arkitekturen och hitta de tre största riskerna.",
        "member_roles": ["arkitekt", "sakerhet"],
        "timeout_seconds": 120,
        "output_schema": "kimi_swarm_result_v1",
        "mode": "analysis_only",
    }


class KimiSwarmContractTest(unittest.TestCase):
    def test_payload_accepteras_och_hash_ar_stabil(self):
        clean = validate_payload(payload())
        self.assertEqual(sha256_json(clean), sha256_json(dict(reversed(list(clean.items())))))

    def test_okanda_falt_och_dubbel_roll_nekas(self):
        bad = payload() | {"kommando": "rm -rf /"}
        with self.assertRaisesRegex(ValueError, "okända fält"):
            validate_payload(bad)
        bad = payload() | {"member_roles": ["arkitekt", "arkitekt"]}
        with self.assertRaisesRegex(ValueError, "unika"):
            validate_payload(bad)

    def test_openclaw_felsvar_nekas(self):
        with self.assertRaisesRegex(RuntimeError, "nekade"):
            _reply_text({"ok": False, "error": {"message": "no credit"}})

    def test_runner_gor_medlemmar_och_syntes(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "job.json"
            path.write_text(json.dumps({
                "id": "11111111-1111-1111-1111-111111111111",
                "agent_profile": "kimi-swarm-v1",
                "payload": payload(),
            }))
            with mock.patch(
                "cloud.kain.kimi_swarm_runner._run_agent",
                side_effect=["A", "B", "Syntes"],
            ) as call:
                result = run(path)
            self.assertEqual(call.call_count, 3)
            self.assertEqual(result["kind"], "kimi_swarm_result")
            self.assertEqual(len(result["member_reports"]), 2)
            self.assertEqual(len(result["input_sha256"]), 64)
            self.assertEqual(len(result["output_sha256"]), 64)

    def test_main_skriver_poller_resultat_utan_pahittad_kostnad(self):
        with tempfile.TemporaryDirectory() as tmp:
            job_id = "11111111-1111-1111-1111-111111111111"
            path = Path(tmp) / f"job-{job_id}.json"
            path.write_text(json.dumps({
                "id": job_id,
                "agent_profile": "kimi-swarm-v1",
                "payload": payload(),
            }))
            with mock.patch(
                "cloud.kain.kimi_swarm_runner._run_agent",
                side_effect=["A", "B", "S"],
            ):
                self.assertEqual(main([str(path)]), 0)
            data = json.loads((Path(tmp) / f"result-{job_id}.json").read_text())
            self.assertEqual(data["status"], "completed")
            self.assertNotIn("cost_sek", data)
            self.assertNotIn("cost_receipt", data)


if __name__ == "__main__":
    unittest.main()
