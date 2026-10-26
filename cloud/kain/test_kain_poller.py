"""Tester för Kains poller (149). Inga nätverksanrop, inga riktiga token.

Täcker: fel/rätt token, token i URL, idempotens vid omstart, dubbel claim,
lease-expiry, scope/size i envelopen, secretredigering, restart-återställning
och att poller aldrig rör service_role eller kör shell-kommandon från uppdrag.
"""

from __future__ import annotations

import inspect
import io
import json
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

from cloud.kain import gateway as gateway_modul
from cloud.kain import poller as poller_modul
from cloud.kain.envelope import Envelope, validera
from cloud.kain.gateway import Gateway, GatewayError, GatewayObehorig, GatewaySparr
from cloud.kain.poller import Poller, load_config
from cloud.kain.redact import redact

RATT_TOKEN = "zkain_" + "ab" * 32
FEL_TOKEN = "zkain_" + "zz" * 32  # ogiltigt: 'z' är inte hex
WS = "11111111-2222-3333-4444-555555555555"
WS_ANNAN = "22222222-3333-4444-5555-666666666666"
JOBB = "3f6f8b9a-2c1d-4e5f-8a9b-0c1d2e3f4a5b"


def jobb(**over):
    bas = {
        "id": JOBB,
        "workspace_id": WS,
        "agent_profile": "kain-main",
        "payload": {"uppgift": "testa"},
        "status": "claimed",
        "attempts": 1,
        "max_attempts": 3,
        "lease_until": "2030-01-01T00:00:00+00:00",
        "fence": 1,
    }
    bas.update(over)
    return bas


def gateway_stub(**over):
    g = Gateway.__new__(Gateway)
    for nyckel, värde in {"url": "https://gateway.example/kain-gateway", "token": RATT_TOKEN,
                          "instance": "kain-test", **over}.items():
        object.__setattr__(g, nyckel, värde)
    return g


def http_fel(code: int, kropp: dict) -> gateway_modul.urllib.error.HTTPError:
    return gateway_modul.urllib.error.HTTPError(
        "https://gateway.example/kain-gateway", code, "fel", {},
        io.BytesIO(json.dumps(kropp).encode("utf-8")),
    )


class FejkProcess:
    def __init__(self, returncode: int, stderr: str = ""):
        self.returncode = returncode
        self.pid = 987654321
        self.stderr = stderr
        self.killed = False
        self.waited = False

    def communicate(self, timeout=None):
        return "", self.stderr

    def kill(self):
        self.killed = True

    def wait(self, timeout=None):
        self.waited = True


class GatewayTest(unittest.TestCase):
    def test_fel_token_nekas_i_konstruktorn(self):
        with self.assertRaises(GatewayError) as fel:
            Gateway(url="https://gateway.example/kain-gateway", token=FEL_TOKEN, instance="kain-test")
        self.assertIn("fel format", str(fel.exception))
        with self.assertRaises(GatewayError):
            Gateway(url="https://gateway.example/kain-gateway", token="någotannat", instance="kain-test")

    def test_http_url_nekas(self):
        with self.assertRaises(GatewayError):
            Gateway(url="http://gateway.example/kain-gateway", token=RATT_TOKEN, instance="kain-test")

    def test_token_i_url_nekas(self):
        with self.assertRaises(GatewayError):
            Gateway(url="https://gateway.example/kain-gateway?token=" + RATT_TOKEN,
                    token=RATT_TOKEN, instance="kain-test")

    def test_rätt_token_accepteras(self):
        self.assertTrue(gateway_stub()._token_ok())

    def test_url_som_byggs_innehåller_aldrig_token(self):
        g = gateway_stub()
        with mock.patch.object(gateway_modul.urllib.request, "urlopen") as urlopen:
            urlopen.return_value.__enter__ = lambda s: s
            urlopen.return_value.__exit__ = lambda *a: False
            urlopen.return_value.read.return_value = json.dumps(
                {"contract_version": 2, "resultat": {"job": None}}).encode()
            g.claim()
        request = urlopen.call_args.args[0]
        self.assertNotIn(RATT_TOKEN, request.full_url)
        self.assertEqual(request.headers.get("Authorization"), f"Bearer {RATT_TOKEN}")

    def test_401_gör_obehörig(self):
        g = gateway_stub()
        fel = http_fel(401, {"fel": {"kod": "obehorig", "meddelande": "obehorig"}})
        with mock.patch.object(gateway_modul.urllib.request, "urlopen", side_effect=fel):
            with self.assertRaises(GatewayObehorig) as fel_ut:
                g.claim()
        self.assertNotIn(RATT_TOKEN, str(fel_ut.exception))

    def test_409_gör_sparr(self):
        g = gateway_stub()
        fel = http_fel(409, {"fel": {"kod": "sparr", "meddelande": "leasen har gått ut"}})
        with mock.patch.object(gateway_modul.urllib.request, "urlopen", side_effect=fel):
            with self.assertRaises(GatewaySparr):
                g.heartbeat(JOBB, 1)

    def test_500_blir_gateway_error_utan_inämdetaljer(self):
        g = gateway_stub()
        fel = http_fel(500, {"fel": {"kod": "internt_fel", "meddelande": "internt fel"}})
        with mock.patch.object(gateway_modul.urllib.request, "urlopen", side_effect=fel):
            with self.assertRaises(GatewayError) as fel_ut:
                g.claim()
        self.assertNotIn("connection", str(fel_ut.exception))

    def test_nätverksfel_redigerar_orsak(self):
        g = gateway_stub()
        with mock.patch.object(gateway_modul.urllib.request, "urlopen",
                               side_effect=OSError("connection refused 10.0.0.1:443")):
            with self.assertRaises(GatewayError) as fel:
                g.claim()
        self.assertNotIn("10.0.0.1", str(fel.exception))
        self.assertNotIn("refused", str(fel.exception))


class EnvelopeTest(unittest.TestCase):
    def konfig(self):
        return frozenset({WS}), frozenset({"kain-main"})

    def test_giltigt_jobb_accepteras(self):
        env, fel = validera(jobb(), *self.konfig())
        self.assertIsNone(fel)
        self.assertEqual(env.job_id, JOBB)

    def test_fence_saknas_eller_ar_bool_nekas(self):
        _, fel = validera(jobb(fence=None), *self.konfig())
        self.assertIn("fence", fel)
        _, fel = validera(jobb(fence=True), *self.konfig())
        self.assertIn("fence", fel)
        _, fel = validera(jobb(fence=0), *self.konfig())
        self.assertIn("fence", fel)

    def test_scope_utanför_workspaces_nekas(self):
        _, fel = validera(jobb(workspace_id=WS_ANNAN), *self.konfig())
        self.assertIn("arbetsyta", fel)

    def test_agent_profile_utanför_allowlist_nekas(self):
        _, fel = validera(jobb(agent_profile="root"), *self.konfig())
        self.assertIn("agent_profile", fel)

    def test_stor_payload_nekas(self):
        _, fel = validera(jobb(payload={"data": "x" * 70000}), *self.konfig())
        self.assertIn("64 KiB", fel)

    def test_ovantade_falt_nekas(self):
        _, fel = validera(jobb(hemlig_nyckel="x"), *self.konfig())
        self.assertIn("okända fält", fel)

    def test_payload_som_sträng_nekas(self):
        _, fel = validera(jobb(payload="rm -rf /"), *self.konfig())
        self.assertIn("objekt", fel)

    def test_till_resultat_bygger_complete(self):
        env, _ = validera(jobb(), *self.konfig())
        kropp = env.till_resultat("failed", None, "något gick sönder")
        self.assertEqual(kropp["status"], "failed")
        self.assertNotIn("result", kropp)
        kropp = Envelope.till_resultat(env, "completed", {"svar": 1}, None)
        self.assertEqual(kropp["status"], "completed")
        self.assertEqual(kropp["result"], {"svar": 1})


class PollerTest(unittest.TestCase):
    def setUp(self):
        self.real_killpg = os.killpg
        group_patch = mock.patch.object(poller_modul.os, "killpg")
        self.group_signal = group_patch.start()
        self.addCleanup(group_patch.stop)
        progress_patch = mock.patch.object(Gateway, "progress", return_value={})
        progress_patch.start()
        self.addCleanup(progress_patch.stop)

    def test_verklig_runner_skriver_dokumenterad_resultatfil(self):
        config, spool = self.sattupp(KAIN_RUNNER=sys.executable)
        runner = spool / "runner.py"
        runner.write_text(
            'import json, pathlib, sys\n'
            'p = pathlib.Path(sys.argv[1])\n'
            'job = json.loads(p.read_text())\n'
            'result = p.with_name("result-" + job["id"] + ".json")\n'
            'result.write_text(json.dumps({"status": "completed", "result": "LOCAL_ONLY"}))\n'
        )
        from dataclasses import replace
        config = replace(config, runner=(sys.executable, str(runner)))
        poller = Poller(config)
        with mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller.gateway, "complete") as complete:
            poller.hantera_jobb(jobb())
        self.assertEqual(complete.call_args.kwargs["resultat"], "LOCAL_ONLY")
        self.assertFalse((spool / f"result-{JOBB}.json").exists())

    def test_nekad_running_startar_aldrig_runner(self):
        for error in (GatewaySparr("lease lost"), GatewayObehorig("revoked"), GatewayError("unavailable")):
            with self.subTest(error=type(error).__name__):
                config, _ = self.sattupp()
                poller = Poller(config)
                with mock.patch.object(poller.gateway, "kor", side_effect=error), \
                     mock.patch.object(poller.gateway, "release"), \
                     mock.patch.object(poller.gateway, "complete") as complete, \
                     mock.patch.object(poller_modul.subprocess, "Popen", return_value=FejkProcess(1)) as popen:
                    if isinstance(error, GatewayObehorig):
                        with self.assertRaises(SystemExit) as stopped:
                            poller.hantera_jobb(jobb())
                        self.assertEqual(stopped.exception.code, 3)
                    else:
                        poller.hantera_jobb(jobb())
                popen.assert_not_called()
                complete.assert_not_called()

    def test_service_stoppar_permanenta_fel(self):
        unit = Path(__file__).with_name("kain-poller.service").read_text()
        values = dict(line.split("=", 1) for line in unit.splitlines() if "=" in line and not line.startswith("#"))
        self.assertEqual(values["Restart"], "on-failure")
        self.assertEqual(set(values["RestartPreventExitStatus"].split()), {"2", "3", "4"})
        self.assertEqual(values["ProtectHome"], "read-only")
        writable = set(values["ReadWritePaths"].split())
        self.assertIn("%h/.openclaw/agents/kain-main", writable)
        self.assertNotIn("%h", writable)
        self.assertNotIn("/root", writable)

    def test_installation_startar_inte_och_bevarar_env(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            conf = home / ".config/kain"
            conf.mkdir(parents=True)
            env_file = conf / "kain.env"
            env_file.write_text("EXISTING=preserved\n")
            binary = home / "systemctl"
            binary.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$HOME/calls"\nexit "${SYSTEMCTL_EXIT:-0}"\n')
            binary.chmod(0o700)
            env = {**os.environ, "HOME": tmp, "PATH": tmp + os.pathsep + os.defpath}
            script = Path(__file__).with_name("install.sh")
            result = subprocess.run(["sh", str(script)], env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((home / "calls").read_text().splitlines(), ["--user daemon-reload"])
            self.assertEqual(env_file.read_text(), "EXISTING=preserved\n")
            self.assertEqual(env_file.stat().st_mode & 0o777, 0o600)
            env["SYSTEMCTL_EXIT"] = "1"
            result = subprocess.run(["sh", str(script)], env=env, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)

    def sattupp(self, **env_over):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        spool = Path(tmp.name) / "spool"
        env = {
            "KAIN_GATEWAY_URL": "https://gateway.example/kain-gateway",
            "KAIN_BEARER_TOKEN": RATT_TOKEN,
            "KAIN_INSTANCE": "kain-test",
            "KAIN_WORKSPACES": WS,
            "KAIN_AGENT_PROFILES": "kain-main",
            "KAIN_RUNNER": "python3 /opt/kain/runner.py",
            "KAIN_SPOOL": str(spool),
        }
        env.update(env_over)
        return load_config(env), spool

    def test_load_config_fail_closed(self):
        nycklar = {
            "KAIN_GATEWAY_URL": "https://gateway.example/kain-gateway",
            "KAIN_BEARER_TOKEN": RATT_TOKEN,
            "KAIN_WORKSPACES": WS,
            "KAIN_AGENT_PROFILES": "kain-main",
            "KAIN_RUNNER": "true",
        }
        for nyckel in nycklar:
            env = dict(nycklar)
            del env[nyckel]
            with self.assertRaises(ValueError, msg=nyckel):
                load_config(env)

    def test_aterstall_omstart_frigor_gamla_claims(self):
        config, spool = self.sattupp()
        poller = Poller(config)
        (spool / f"claim-{JOBB}.json").write_text(json.dumps({
            "state_version": 2, "phase": "claimed", "job_id": JOBB, "fence": 1,
        }))
        with mock.patch.object(poller.gateway, "release") as release:
            poller.aterstall_omstart()
        release.assert_called_once()
        self.assertEqual(release.call_args.args[1], 1)
        self.assertIn("omstart", release.call_args.args[2])
        self.assertFalse((spool / f"claim-{JOBB}.json").exists())

    def test_dubbel_claim_kor_inte_runner(self):
        config, _ = self.sattupp()
        poller = Poller(config)
        with mock.patch.object(poller.gateway, "claim", return_value=None), \
             mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller_modul.time, "sleep"), \
             mock.patch.object(poller_modul.subprocess, "Popen") as popen:
            poller.loop(varv=3)
        complete.assert_not_called()
        popen.assert_not_called()

    def test_ogiltig_envelope_permanent_failas(self):
        config, _ = self.sattupp()
        poller = Poller(config)
        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller_modul.subprocess, "Popen") as popen:
            poller.hantera_jobb(jobb(workspace_id=WS_ANNAN))
        complete.assert_called_once()
        self.assertEqual(complete.call_args.args[1], 1)
        self.assertEqual(complete.call_args.args[2], "failed")
        self.assertIn("envelope_invalid", complete.call_args.kwargs["fel"])
        popen.assert_not_called()

    def test_lang_korning_forlangar_leasen_med_heartbeat(self):
        config, spool = self.sattupp()
        poller = Poller(config)

        class LangProcess(FejkProcess):
            def communicate(self, timeout=None):
                time.sleep(0.05)
                return "", ""

        def fejk_runner(argv, **_):
            (spool / f"result-{JOBB}.json").write_text(json.dumps({
                "status": "completed", "result": {"svar": "klart"},
            }))
            return LangProcess(0)

        with mock.patch.object(poller_modul, "HEARTBEAT_INTERVAL_S", 0.01), \
             mock.patch.object(poller.gateway, "heartbeat", return_value={}) as heartbeat, \
             mock.patch.object(poller.gateway, "complete"), \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            poller.hantera_jobb(jobb())

        self.assertGreaterEqual(heartbeat.call_count, 1)
        heartbeat.assert_called_with(JOBB, 1, poller_modul.LEASE_SECONDS)

    def test_runner_lyckas_rapporterar_complete(self):
        config, spool = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            (spool / f"result-{JOBB}.json").write_text(json.dumps({
                "status": "completed", "result": {"svar": "klart"},
                "tokens_in": 10, "tokens_out": 20, "cost_sek": 0.5,
                "cost_receipt": {
                    "status": "verified",
                    "provider": "kimi",
                    "receipt_id": "receipt-123",
                    "observed_at": "2026-10-25T10:00:00Z",
                    "amount_sek": 0.5,
                },
            }))
            return FejkProcess(0)

        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "progress") as progress, \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            poller.hantera_jobb(jobb())
        complete.assert_called_once_with(JOBB, 1, "completed", resultat={"svar": "klart"},
                                         fel=None, tokens_in=10, tokens_out=20, cost_sek=0.5)
        self.assertEqual([call.args[2]["type"] for call in progress.call_args_list],
                         ["runner_spawned", "cost_receipt"])

    def test_runner_utan_kostnadskvitto_rapporterar_null(self):
        config, spool = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            (spool / f"result-{JOBB}.json").write_text(json.dumps({
                "status": "completed", "result": {"svar": "klart"},
            }))
            return FejkProcess(0)

        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            poller.hantera_jobb(jobb())
        self.assertIsNone(complete.call_args.kwargs["cost_sek"])

    def test_runnerfel_sista_forsok_utelamnar_kostnad(self):
        config, _ = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            return FejkProcess(1, "runnerfel")

        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            poller.hantera_jobb(jobb(attempts=3, max_attempts=3))
        complete.assert_called_once()
        self.assertEqual(complete.call_args.args[:3], (JOBB, 1, "failed"))
        self.assertNotIn("cost_sek", complete.call_args.kwargs)

    def test_runner_med_secret_i_stderr_redigeras(self):
        config, _ = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            return FejkProcess(1, "sk-kimi-HEMLIG12345 exploderade")

        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "release") as release, \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            poller.hantera_jobb(jobb())
        release.assert_not_called()
        complete.assert_called_once()
        self.assertEqual(complete.call_args.args[:3], (JOBB, 1, "failed"))
        self.assertIn("okand_kostnad", complete.call_args.kwargs["fel"])
        self.assertNotIn("sk-kimi-HEMLIG12345", complete.call_args.kwargs["fel"])
        self.assertNotIn("cost_sek", complete.call_args.kwargs)

    def test_lease_expiry_under_korning_frigors(self):
        config, spool = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            (spool / f"result-{JOBB}.json").write_text(json.dumps({"status": "completed"}))
            return FejkProcess(0)
        with mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller.gateway, "complete", side_effect=GatewaySparr("leasen har gått ut")), \
             mock.patch.object(poller.gateway, "release") as release, \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            with self.assertRaises(SystemExit) as stopped:
                poller.hantera_jobb(jobb())
        self.assertEqual(stopped.exception.code, poller_modul.BLOCKED_EXIT)
        release.assert_not_called()
        self.assertTrue((spool / f"claim-{JOBB}.json").exists())
        self.assertEqual(json.loads(poller.health_fil.read_text())["status"], "blocked")

    def test_token_nekas_avbryter_med_exit_3(self):
        config, _ = self.sattupp()
        poller = Poller(config)
        with mock.patch.object(poller.gateway, "claim", side_effect=GatewayObehorig("obehorig")):
            with self.assertRaises(SystemExit) as fel:
                poller.loop(varv=1)
        self.assertEqual(fel.exception.code, 3)

    def test_ingen_shell_och_ingen_service_role(self):
        poller_käll = inspect.getsource(poller_modul)
        self.assertNotIn("shell=True", poller_käll)
        self.assertIn("shell=False", poller_käll)
        for modul in (poller_modul, gateway_modul):
            käll = inspect.getsource(modul)
            self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", käll)
            self.assertNotIn("service_role", käll)


    def test_kostnad_utan_verifierat_kvitto_blir_okand(self):
        config, spool = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            (spool / f"result-{JOBB}.json").write_text(json.dumps({
                "status": "completed", "result": {"svar": "klart"},
                "cost_sek": 0,
            }))
            return FejkProcess(0)

        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "progress") as progress, \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            poller.hantera_jobb(jobb())
        self.assertIsNone(complete.call_args.kwargs["cost_sek"])
        progress.assert_called_once_with(JOBB, 1, {"type": "runner_spawned"})

    def test_post_spawn_faults_never_release_retry_or_spawn_twice(self):
        for fault in ("event", "state", "persistent-state", "kill", "wait"):
            with self.subTest(fault=fault):
                config, spool = self.sattupp()
                poller = Poller(config)
                process = mock.Mock(spec=FejkProcess)
                process.returncode = 0
                process.pid = 987654321
                self.group_signal.reset_mock(side_effect=True)
                process.communicate.return_value = ("", "")
                if fault == "kill":
                    self.group_signal.side_effect = OSError("kill failed")
                if fault == "wait":
                    process.wait.side_effect = subprocess.TimeoutExpired("runner", 5)
                update = poller._uppdatera_state
                def state_fault(path, **changes):
                    if fault in ("state", "persistent-state") and (
                        changes.get("phase") == "provider_boundary"
                        or (fault == "persistent-state" and changes.get("phase") == "unknown_cost")
                    ):
                        raise OSError("state failed")
                    return update(path, **changes)
                with mock.patch.object(poller, "_uppdatera_state", side_effect=state_fault), \
                     mock.patch.object(poller.gateway, "kor", return_value={}), \
                     mock.patch.object(poller.gateway, "progress", side_effect=GatewayError("event failed")) as progress, \
                     mock.patch.object(poller.gateway, "complete") as complete, \
                     mock.patch.object(poller.gateway, "release") as release, \
                     mock.patch.object(poller_modul.subprocess, "Popen", return_value=process) as popen:
                    if fault in ("kill", "wait", "persistent-state"):
                        with self.assertRaises(SystemExit) as stopped:
                            poller.hantera_jobb(jobb())
                        self.assertEqual(stopped.exception.code, poller_modul.BLOCKED_EXIT)
                        self.assertTrue((spool / f"claim-{JOBB}.json").exists())
                        complete.assert_not_called()
                    else:
                        poller.hantera_jobb(jobb())
                        complete.assert_called_once()
                        self.assertIn("okand_kostnad", complete.call_args.kwargs["fel"])
                        self.assertIsNone(complete.call_args.kwargs.get("cost_sek"))
                    process.kill.assert_not_called()
                    self.assertEqual(self.group_signal.call_args_list,
                        [mock.call(process.pid, signal.SIGTERM), mock.call(process.pid, signal.SIGKILL)])
                    self.assertEqual(process.wait.call_args_list,
                        [mock.call(timeout=2), mock.call(timeout=3)])
                    process.communicate.assert_not_called()
                    popen.assert_called_once()
                    release.assert_not_called()
                    self.assertEqual(progress.call_count, 0 if fault in ("state", "persistent-state") else 1)

    def test_unsupported_platform_fails_before_spool_or_process_creation(self):
        for platform in ("win32", "darwin"):
            with self.subTest(platform=platform), \
                 mock.patch.object(poller_modul.sys, "platform", platform), \
                 mock.patch.object(poller_modul.os, "uname") as uname, \
                 mock.patch.object(Path, "mkdir") as mkdir, \
                 mock.patch.object(poller_modul.subprocess, "Popen") as popen:
                with self.assertRaisesRegex(ValueError, "Linux/POSIX"):
                    load_config({})
                uname.assert_not_called()
                mkdir.assert_not_called()
                popen.assert_not_called()

    def test_normal_null_result_reporting_denials_block_with_result_ready_state(self):
        for error_type in (GatewayObehorig, GatewaySparr):
            with self.subTest(error=error_type.__name__):
                config, spool = self.sattupp()
                poller = Poller(config)
                def runner(*_, **__):
                    (spool / f"result-{JOBB}.json").write_text(json.dumps({
                        "status": "completed", "result": "synthetic", "cost_sek": None}))
                    return FejkProcess(0)
                with mock.patch.object(poller.gateway, "kor", return_value={}), \
                     mock.patch.object(poller.gateway, "progress") as progress, \
                     mock.patch.object(poller.gateway, "complete", side_effect=error_type("denied")) as complete, \
                     mock.patch.object(poller.gateway, "release") as release, \
                     mock.patch.object(poller_modul.subprocess, "Popen", side_effect=runner) as popen:
                    with self.assertRaises(SystemExit) as stopped:
                        poller.hantera_jobb(jobb())
                self.assertEqual(stopped.exception.code, poller_modul.BLOCKED_EXIT)
                self.assertEqual(json.loads(poller.health_fil.read_text())["status"], "blocked")
                state = json.loads((spool / f"claim-{JOBB}.json").read_text())
                self.assertEqual(state["phase"], "result_ready")
                self.assertIsNone(state["resultat"]["cost_sek"])
                complete.assert_called_once()
                self.assertIsNone(complete.call_args.kwargs["cost_sek"])
                progress.assert_called_once_with(JOBB, 1, {"type": "runner_spawned"})
                release.assert_not_called()
                popen.assert_called_once()

    def test_recovery_null_result_reporting_denials_stop_restart_loop(self):
        for error_type in (GatewayObehorig, GatewaySparr):
            with self.subTest(error=error_type.__name__):
                config, spool = self.sattupp()
                poller = Poller(config)
                envelope, error = validera(jobb(), config.tillatna_workspaces, config.tillatna_profiler)
                self.assertIsNone(error)
                state_path = poller._skriv_state(envelope)
                poller._uppdatera_state(state_path, phase="result_ready", resultat={
                    "status": "completed", "result": "synthetic", "cost_sek": None})
                with mock.patch.object(poller.gateway, "complete", side_effect=error_type("denied")) as complete, \
                     mock.patch.object(poller.gateway, "progress") as progress, \
                     mock.patch.object(poller.gateway, "release") as release, \
                     mock.patch.object(poller_modul.subprocess, "Popen") as popen:
                    with self.assertRaises(SystemExit) as stopped:
                        poller.aterstall_omstart()
                self.assertEqual(stopped.exception.code, poller_modul.BLOCKED_EXIT)
                self.assertEqual(json.loads(poller.health_fil.read_text())["status"], "blocked")
                state = json.loads(state_path.read_text())
                self.assertEqual(state["phase"], "result_ready")
                self.assertIsNone(state["resultat"]["cost_sek"])
                complete.assert_called_once()
                self.assertIsNone(complete.call_args.kwargs["cost_sek"])
                progress.assert_not_called()
                release.assert_not_called()
                popen.assert_not_called()

    def test_unknown_cost_reporting_denials_keep_state_and_exit_blocked(self):
        for error_type in (GatewaySparr, GatewayObehorig):
            with self.subTest(error=error_type.__name__):
                config, spool = self.sattupp()
                poller = Poller(config)
                with mock.patch.object(poller.gateway, "kor", return_value={}), \
                     mock.patch.object(poller.gateway, "progress", side_effect=GatewayError("event failed")), \
                     mock.patch.object(poller.gateway, "complete", side_effect=error_type("denied")) as complete, \
                     mock.patch.object(poller.gateway, "release") as release, \
                     mock.patch.object(poller_modul.subprocess, "Popen", return_value=FejkProcess(0)) as popen:
                    with self.assertRaises(SystemExit) as stopped:
                        poller.hantera_jobb(jobb())
                self.assertEqual(stopped.exception.code, poller_modul.BLOCKED_EXIT)
                self.assertEqual(json.loads(poller.health_fil.read_text())["status"], "blocked")
                self.assertEqual(json.loads((spool / f"claim-{JOBB}.json").read_text())["phase"], "unknown_cost")
                complete.assert_called_once()
                release.assert_not_called()
                popen.assert_called_once()

    def test_real_runner_and_term_resistant_grandchild_stop_together(self):
        from dataclasses import replace
        config, spool = self.sattupp()
        sentinel = spool / "grandchild-heartbeat"
        pids = spool / "process-pids.json"
        grandchild = spool / "grandchild.py"
        grandchild.write_text(
            "import pathlib,signal,sys,time\n"
            "signal.signal(signal.SIGTERM, signal.SIG_IGN)\n"
            "p=pathlib.Path(sys.argv[1])\n"
            "while True:\n"
            " with p.open('a') as f: f.write('alive\\n'); f.flush()\n"
            " time.sleep(0.02)\n")
        runner = spool / "runner-tree.py"
        runner.write_text(
            "import json,os,pathlib,subprocess,sys,time\n"
            f"child=subprocess.Popen([sys.executable,{str(grandchild)!r},{str(sentinel)!r}])\n"
            f"pathlib.Path({str(pids)!r}).write_text(json.dumps([os.getpid(),child.pid]))\n"
            "while True: time.sleep(0.05)\n")
        poller = Poller(replace(config, runner=(sys.executable, str(runner))))
        def fail_after_descendant_started(*_):
            until = time.monotonic() + 5
            while time.monotonic() < until:
                if pids.exists() and sentinel.exists() and sentinel.stat().st_size:
                    raise GatewayError("synthetic event failure after descendant start")
                time.sleep(0.01)
            self.fail("synthetic process tree did not start")
        real_popen = poller_modul.subprocess.Popen
        self.group_signal.side_effect = self.real_killpg
        try:
            with mock.patch.object(poller.gateway, "kor", return_value={}), \
                 mock.patch.object(poller.gateway, "progress", side_effect=fail_after_descendant_started) as progress, \
                 mock.patch.object(poller.gateway, "complete") as complete, \
                 mock.patch.object(poller.gateway, "release") as release, \
                 mock.patch.object(poller_modul.subprocess, "Popen", wraps=real_popen) as popen:
                started = time.monotonic()
                poller.hantera_jobb(jobb())
                self.assertLess(time.monotonic() - started, 8)
            popen.assert_called_once()
            self.assertTrue(popen.call_args.kwargs["start_new_session"])
            progress.assert_called_once_with(JOBB, 1, {"type": "runner_spawned"})
            release.assert_not_called()
            complete.assert_called_once()
            self.assertIn("okand_kostnad", complete.call_args.kwargs["fel"])
            leader, descendant = json.loads(pids.read_text())
            def stopped(pid):
                try:
                    return Path(f"/proc/{pid}/stat").read_text().split()[2] == "Z"
                except FileNotFoundError:
                    return True
            until = time.monotonic() + 3
            while time.monotonic() < until and not (stopped(leader) and stopped(descendant)):
                time.sleep(0.01)
            self.assertTrue(stopped(leader), "runner is still live")
            self.assertTrue(stopped(descendant), "provider grandchild is still live")
            size = sentinel.stat().st_size
            time.sleep(0.1)
            self.assertEqual(sentinel.stat().st_size, size)
        finally:
            if pids.exists():
                try:
                    self.real_killpg(json.loads(pids.read_text())[0], signal.SIGKILL)
                except ProcessLookupError:
                    pass
            self.group_signal.side_effect = None

    def test_process_crash_after_popen_before_event_cannot_rerun(self):
        config, spool = self.sattupp()
        runner = spool / "local-runner.py"
        runner.write_text("# synthetic local child, no provider or network\n")
        script = """
import os, sys
from pathlib import Path
from unittest import mock
from cloud.kain.poller import Poller
from cloud.kain import poller as module
from cloud.kain.test_kain_poller import jobb
from cloud.kain.poller import load_config
config=load_config({
 'KAIN_GATEWAY_URL':'https://gateway.example/kain-gateway',
 'KAIN_BEARER_TOKEN':'zkain_'+'ab'*32, 'KAIN_INSTANCE':'crash-test',
 'KAIN_WORKSPACES':'11111111-2222-3333-4444-555555555555',
 'KAIN_AGENT_PROFILES':'kain-main',
 'KAIN_RUNNER':sys.executable+' '+sys.argv[2], 'KAIN_SPOOL':sys.argv[1]})
poller=Poller(config)
real_popen=module.subprocess.Popen
def crash_after_spawn(*args, **kwargs):
 child=real_popen(*args, **kwargs)
 child.wait(timeout=5)
 Path(sys.argv[1], 'spawn-proof').write_text('one local child')
 os._exit(77)
with mock.patch.object(poller.gateway,'kor',return_value={}), mock.patch.object(module.subprocess,'Popen',side_effect=crash_after_spawn):
 poller.hantera_jobb(jobb())
"""
        result = subprocess.run([sys.executable, "-c", script, str(spool), str(runner)],
                                cwd=Path(__file__).resolve().parents[2], capture_output=True, text=True)
        self.assertEqual(result.returncode, 77, result.stderr)
        self.assertTrue((spool / "spawn-proof").exists())
        state = json.loads((spool / f"claim-{JOBB}.json").read_text())
        self.assertEqual(state["phase"], "runner_starting")
        # A fresh object sees only disk state and no persisted start event.
        poller = Poller(config)
        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "progress") as progress, \
             mock.patch.object(poller.gateway, "release") as release, \
             mock.patch.object(poller_modul.subprocess, "Popen") as popen:
            poller.aterstall_omstart()
        complete.assert_called_once()
        self.assertIn("okand_kostnad", complete.call_args.kwargs["fel"])
        self.assertIsNone(complete.call_args.kwargs.get("cost_sek"))
        progress.assert_not_called()
        release.assert_not_called()
        popen.assert_not_called()

    def test_nonfinite_or_negative_cost_is_rejected_before_reporting(self):
        for value in (-1, float("nan"), float("inf"), -float("inf")):
            with self.subTest(value=value), self.assertRaises(RuntimeError):
                Poller._validera_resultat({"status": "completed", "cost_sek": value})

    def test_omstart_efter_providergrans_frigor_aldrig(self):
        config, spool = self.sattupp()
        poller = Poller(config)
        state = spool / f"claim-{JOBB}.json"
        state.write_text(json.dumps({
            "state_version": 2,
            "phase": "provider_boundary",
            "job_id": JOBB,
            "workspace_id": WS,
            "agent_profile": "kain-main",
            "attempts": 1,
            "max_attempts": 3,
            "fence": 1,
        }))
        with mock.patch.object(poller.gateway, "complete") as complete, \
             mock.patch.object(poller.gateway, "release") as release:
            poller.aterstall_omstart()
        release.assert_not_called()
        complete.assert_called_once()
        self.assertIn("okand_kostnad", complete.call_args.kwargs["fel"])
        self.assertFalse(state.exists())

    def test_completefel_efter_resultat_stoppar_och_bevarar_state(self):
        config, spool = self.sattupp()
        poller = Poller(config)

        def fejk_runner(argv, **_):
            (spool / f"result-{JOBB}.json").write_text(json.dumps({
                "status": "completed", "result": {"svar": "klart"},
            }))
            return FejkProcess(0)

        with mock.patch.object(poller.gateway, "complete", side_effect=GatewayError("nere")), \
             mock.patch.object(poller.gateway, "kor", return_value={}), \
             mock.patch.object(poller_modul.subprocess, "Popen", side_effect=fejk_runner):
            with self.assertRaises(SystemExit) as stopped:
                poller.hantera_jobb(jobb())
        self.assertEqual(stopped.exception.code, poller_modul.BLOCKED_EXIT)
        state = spool / f"claim-{JOBB}.json"
        self.assertTrue(state.exists())
        self.assertEqual(json.loads(state.read_text())["phase"], "result_ready")

    def test_healthfil_ar_sekretessfri_och_skyddad(self):
        config, _ = self.sattupp()
        poller = Poller(config)
        poller._skriv_health("idle", claim_ok=True)
        text = poller.health_fil.read_text()
        self.assertNotIn(RATT_TOKEN, text)
        self.assertNotIn("gateway.example", text)
        self.assertEqual(poller.health_fil.stat().st_mode & 0o777, 0o600)


class RedactTest(unittest.TestCase):
    def test_kanda_monster(self):
        text = "sk-kimi-ABCDEFGH12345 ghp_abcdefghijklmnop zkain_" + "ab" * 32
        rensat = redact(text)
        self.assertNotIn("sk-kimi-ABCDEFGH12345", rensat)
        self.assertNotIn("ghp_abcdefghijklmnop", rensat)
        self.assertNotIn("zkain_", rensat)
        self.assertIn("[REDAKT]", rensat)


if __name__ == "__main__":
    unittest.main()

