from __future__ import annotations

import json
import hashlib
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from cloud.kain.kimi_swarm_contract import sha256_json, validate_payload
from cloud.kain.kimi_swarm_runner import (
    GOVERNANCE_SHA256,
    GOVERNANCE_SYSTEM,
    _reply_text,
    _run_agent,
    _verify_openclaw,
    main,
    run,
)


def payload() -> dict:
    return {
        "contract_version": 1,
        "kind": "kimi_swarm",
        "goal": "Granska arkitekturen och hitta de tre största riskerna.",
        "member_roles": ["arkitekt", "sakerhet"],
        "timeout_seconds": 120,
        "output_schema": "kimi_swarm_result_v1",
        "mode": "analysis_only",
        "budget_cap_sek": 10.0,
        "model": "moonshot/kimi-k3",
        "max_output_tokens": 2048,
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

    def test_agentkorning_anvander_endast_dedikerad_profil(self):
        response = {
            "ok": True,
            "payloads": [{"text": "Svar"}],
            "meta": {"agentMeta": {"costUsd": 0.01, "sessionId": "session-1"}},
        }
        completed = mock.Mock(returncode=0, stdout=json.dumps(response), stderr="")
        seen: dict[str, str] = {}
        def fake_run(argv, **_kwargs):
            seen["message_path"] = argv[argv.index("--message-file") + 1]
            seen["message"] = Path(seen["message_path"]).read_text(encoding="utf-8")
            return completed
        with mock.patch("cloud.kain.kimi_swarm_runner.subprocess.run", side_effect=fake_run) as call:
            text, cost, external_id = _run_agent("/usr/bin/openclaw", "Uppdrag", 120)
        argv = call.call_args.args[0]
        self.assertEqual(argv[:2], ["/usr/bin/openclaw", "agent"])
        self.assertNotIn("kain-main", argv)
        self.assertEqual(argv[argv.index("--agent") + 1], "kimi-swarm-v1")
        governed = seen["message"]
        self.assertTrue(governed.startswith(GOVERNANCE_SYSTEM + "\n\n"))
        self.assertTrue(governed.endswith("Uppdrag"))
        self.assertIn(GOVERNANCE_SHA256, governed)
        self.assertNotIn("--model", argv)
        self.assertNotIn("--config-override", argv)
        self.assertNotIn("--message", argv)
        self.assertIn("--message-file", argv)
        self.assertFalse(Path(seen["message_path"]).exists())
        self.assertEqual((text, cost, external_id), ("Svar", 0.01, "session-1"))

    def test_governance_flag_journalfors_som_eskalering(self):
        response = {
            "ok": True,
            "payloads": [{"text": "  [GOVERNANCE_FLAG] projektdata riskerar att blandas"}],
            "meta": {"agentMeta": {"costUsd": 0.01, "sessionId": "session-flag"}},
        }
        completed = mock.Mock(returncode=0, stdout=json.dumps(response), stderr="")
        with mock.patch("cloud.kain.kimi_swarm_runner.subprocess.run", return_value=completed):
            with self.assertRaisesRegex(RuntimeError, "governance_escalation"):
                _run_agent("/usr/bin/openclaw", "Uppdrag", 120)

    def test_agent_exec_utan_kostnad_stoppas(self):
        response = {"ok": True, "payloads": [{"text": "Svar"}]}
        completed = mock.Mock(returncode=0, stdout=json.dumps(response), stderr="")
        with mock.patch("cloud.kain.kimi_swarm_runner.subprocess.run", return_value=completed):
            with self.assertRaisesRegex(RuntimeError, "costUsd"):
                _run_agent("/usr/bin/openclaw", "Uppdrag", 120)

    def test_riktig_subprocess_mot_lokalt_fake_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            cli = Path(tmp) / "openclaw"
            cli.write_text(
                "#!/usr/bin/env python3\n"
                "import json,sys\n"
                "assert sys.argv[1] == 'agent'\n"
                "assert sys.argv[sys.argv.index('--agent')+1] == 'kimi-swarm-v1'\n"
                "assert '--model' not in sys.argv and '--config-override' not in sys.argv\n"
                "print(json.dumps({'ok':True,'payloads':[{'text':'fake-svar'}],"
                "'meta':{'agentMeta':{'costUsd':0.02,'sessionId':'fake-session'}}}))\n",
                encoding="utf-8",
            )
            os.chmod(cli, 0o700)
            self.assertEqual(
                _run_agent(str(cli), "Uppdrag", 60),
                ("fake-svar", 0.02, "fake-session"),
            )

    def test_openclaw_binar_kraver_pinad_hash(self):
        with tempfile.TemporaryDirectory() as tmp:
            binary = Path(tmp) / "openclaw"
            binary.write_bytes(b"pinned-openclaw")
            os.chmod(binary, 0o700)
            digest = Path(tmp) / "openclaw.sha256"
            digest.write_text(hashlib.sha256(binary.read_bytes()).hexdigest(), encoding="ascii")
            os.chmod(digest, 0o600)
            self.assertEqual(
                _verify_openclaw(binary, digest, required_uid=os.getuid()),
                str(binary),
            )
            digest.write_text("0" * 64, encoding="ascii")
            with self.assertRaisesRegex(RuntimeError, "matchar inte"):
                _verify_openclaw(binary, digest, required_uid=os.getuid())

    def test_budgetkontroll_stoppar_fore_forsta_anropet(self):
        data = payload() | {"budget_cap_sek": 0.01}
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "job.json"
            path.write_text(json.dumps({
                "id": "11111111-1111-1111-1111-111111111111",
                "agent_profile": "kimi-swarm-v1",
                "payload": data,
            }))
            with mock.patch("cloud.kain.kimi_swarm_runner._openclaw_bin", return_value="/usr/bin/openclaw"):
                with mock.patch("cloud.kain.kimi_swarm_runner._run_agent") as call:
                    with self.assertRaisesRegex(RuntimeError, "budgettaket"):
                        run(path)
            call.assert_not_called()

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
                side_effect=[
                    ("A", 0.01, "member-a"),
                    ("B", 0.01, "member-b"),
                    ("Syntes", 0.01, "synthesis"),
                ],
            ) as call:
                with mock.patch(
                    "cloud.kain.kimi_swarm_runner._openclaw_bin",
                    return_value="/usr/bin/openclaw",
                ):
                    result = run(path)
            self.assertEqual(call.call_count, 3)
            for invoked in call.call_args_list:
                self.assertNotIn("</OWNER_GOAL>", invoked.args[1])
                self.assertIn("OWNER_GOAL_B64:", invoked.args[1])
            self.assertEqual(result["kind"], "kimi_swarm_result")
            self.assertEqual(len(result["member_reports"]), 2)
            self.assertEqual(len(result["passes"]), 3)
            self.assertEqual(
                {item["external_id"] for item in result["passes"]},
                {"member-a", "member-b", "synthesis"},
            )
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
                side_effect=[
                    ("A", 0.01, "member-a"),
                    ("B", 0.01, "member-b"),
                    ("S", 0.01, "synthesis"),
                ],
            ):
                with mock.patch(
                    "cloud.kain.kimi_swarm_runner._openclaw_bin",
                    return_value="/usr/bin/openclaw",
                ):
                    self.assertEqual(main([str(path)]), 0)
            data = json.loads((Path(tmp) / f"result-{job_id}.json").read_text())
            self.assertEqual(data["status"], "completed")
            self.assertNotIn("cost_sek", data)
            self.assertNotIn("cost_receipt", data)


if __name__ == "__main__":
    unittest.main()
