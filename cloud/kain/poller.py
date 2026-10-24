"""Kains uppdragspoller (Project Zeus 149).

Loop: claim → validera envelopen fail-closed → kör konfigurerad agentprofil
via fast argv (aldrig någon shell, aldrig uppdragstext som kommando) →
rapportera complete/fail, eller frigör med backoff vid fel/omstart.
"""

from __future__ import annotations

import argparse
import json
import logging
import os
import signal
import subprocess
import sys
import threading
import time
from dataclasses import dataclass, field
from pathlib import Path

from .envelope import Envelope, validera
from .gateway import Gateway, GatewayError, GatewayObehorig, GatewaySparr
from .redact import redact

LOG = logging.getLogger("kain.poller")

LEASE_SECONDS = 300
HEARTBEAT_MARGIN_S = 60
HEARTBEAT_INTERVAL_S = LEASE_SECONDS - HEARTBEAT_MARGIN_S
RUNNER_TIMEOUT_DEFAULT_S = 1800
RESULT_MAX_BYTES = 262144
BACKOFF_BASE_S = 30
BACKOFF_MAX_S = 3600


@dataclass(frozen=True)
class PollerConfig:
    gateway: Gateway
    tillatna_workspaces: frozenset[str]
    tillatna_profiler: frozenset[str]
    runner: tuple[str, ...]
    spool: Path
    runner_timeout_s: int = RUNNER_TIMEOUT_DEFAULT_S

    def __post_init__(self) -> None:
        if not self.runner:
            raise ValueError("runner måste vara konfigurerad")
        if not self.tillatna_workspaces:
            raise ValueError("minst en arbetsyta måste tillåtas")
        if not self.tillatna_profiler:
            raise ValueError("minst en agentprofil måste tillåtas")
        self.spool.mkdir(parents=True, exist_ok=True)
        os.chmod(self.spool, 0o700)


def load_config(env: dict[str, str] | None = None) -> PollerConfig:
    """Fail-closed: saknad/ogiltig konfiguration kastar ValueError."""
    env = os.environ if env is None else env
    url = env.get("KAIN_GATEWAY_URL", "").strip()
    token = env.get("KAIN_BEARER_TOKEN", "").strip()
    instance = env.get("KAIN_INSTANCE", "").strip() or os.uname().nodename
    workspaces = frozenset(x for x in env.get("KAIN_WORKSPACES", "").split(",") if x.strip())
    profiler = frozenset(x for x in env.get("KAIN_AGENT_PROFILES", "").split(",") if x.strip())
    runner = tuple(x for x in env.get("KAIN_RUNNER", "").split(" ") if x)
    spool = Path(env.get("KAIN_SPOOL", "~/.local/state/kain/spool")).expanduser()
    timeout_s = int(env.get("KAIN_RUNNER_TIMEOUT_S", str(RUNNER_TIMEOUT_DEFAULT_S)))
    fel: list[str] = []
    if not url:
        fel.append("KAIN_GATEWAY_URL saknas")
    if not token:
        fel.append("KAIN_BEARER_TOKEN saknas")
    if not workspaces:
        fel.append("KAIN_WORKSPACES saknas")
    if not profiler:
        fel.append("KAIN_AGENT_PROFILES saknas")
    if not runner:
        fel.append("KAIN_RUNNER saknas")
    if fel:
        raise ValueError("; ".join(fel))
    gateway = Gateway(url=url, token=token, instance=instance)
    return PollerConfig(
        gateway=gateway, tillatna_workspaces=workspaces, tillatna_profiler=profiler,
        runner=runner, spool=spool, runner_timeout_s=timeout_s,
    )


@dataclass
class Poller:
    config: PollerConfig
    gateway: Gateway = field(init=False)

    def __post_init__(self) -> None:
        self.gateway = self.config.gateway
        self._stopp = False
        signal.signal(signal.SIGTERM, self._signal)
        signal.signal(signal.SIGINT, self._signal)

    def _signal(self, *_: object) -> None:
        self._stopp = True

    def aterstall_omstart(self) -> None:
        """Frigör claims från en tidigare körning som dog (state-filer i spool)."""
        for state_fil in sorted(self.config.spool.glob("claim-*.json")):
            try:
                state = json.loads(state_fil.read_text(encoding="utf-8"))
                job_id = state["job_id"]
                fence = state["fence"]
                self.gateway.release(job_id, fence, "omstart: pollern startade om", backoff_seconds=0)
                LOG.info("frigjorde %s efter omstart", job_id)
            except (GatewayError, KeyError, ValueError) as fel:
                LOG.warning("kunde inte frigöra gammal claim %s: %s", state_fil.name, redact(str(fel)))
            finally:
                state_fil.unlink(missing_ok=True)

    def _skriv_state(self, envelope: Envelope) -> Path:
        fil = self.config.spool / f"claim-{envelope.job_id}.json"
        fil.write_text(json.dumps({
            "job_id": envelope.job_id,
            "workspace_id": envelope.workspace_id,
            "agent_profile": envelope.agent_profile,
            "attempts": envelope.attempts,
            "fence": envelope.fence,
        }, ensure_ascii=False), encoding="utf-8")
        os.chmod(fil, 0o600)
        return fil

    def _kör_runner(self, envelope: Envelope, state_fil: Path) -> dict:
        """Kör agentprofilen via fast argv. Ingen shell, uppdraget som fil."""
        envelope_fil = self.config.spool / f"job-{envelope.job_id}.json"
        envelope_fil.write_text(json.dumps({
            "id": envelope.job_id,
            "workspace_id": envelope.workspace_id,
            "agent_profile": envelope.agent_profile,
            "payload": envelope.payload,
            "attempts": envelope.attempts,
            "max_attempts": envelope.max_attempts,
            "fence": envelope.fence,
        }, ensure_ascii=False), encoding="utf-8")
        os.chmod(envelope_fil, 0o600)
        resultat_fil = self.config.spool / f"result-{envelope.job_id}.json"
        process: subprocess.Popen[str] | None = None
        heartbeat_fel: list[Exception] = []
        stop_heartbeat = threading.Event()
        heartbeat_trad: threading.Thread | None = None
        stderr = ""
        try:
            process = subprocess.Popen(
                [*self.config.runner, str(envelope_fil)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                shell=False,  # hårt: aldrig någon shell, aldrig uppdragstext som kommando
                text=True,
            )

            def heartbeat_loop() -> None:
                while not stop_heartbeat.wait(HEARTBEAT_INTERVAL_S):
                    try:
                        self.gateway.heartbeat(envelope.job_id, envelope.fence, LEASE_SECONDS)
                    except (GatewayError, GatewaySparr, GatewayObehorig) as fel:
                        heartbeat_fel.append(fel)
                        try:
                            process.kill()
                        except OSError:
                            pass
                        return

            heartbeat_trad = threading.Thread(
                target=heartbeat_loop,
                name=f"kain-heartbeat-{envelope.job_id}",
                daemon=True,
            )
            heartbeat_trad.start()
            _, stderr = process.communicate(timeout=self.config.runner_timeout_s)
        except subprocess.TimeoutExpired:
            if process is not None:
                process.kill()
                process.wait()
            raise TimeoutError(f"runner översteg {self.config.runner_timeout_s} s") from None
        except OSError as fel:
            raise RuntimeError(f"runner kunde inte startas ({type(fel).__name__})") from None
        finally:
            stop_heartbeat.set()
            if heartbeat_trad is not None:
                heartbeat_trad.join(timeout=5)
            envelope_fil.unlink(missing_ok=True)
        if heartbeat_fel:
            raise GatewayError(
                f"heartbeat misslyckades under körning: {redact(str(heartbeat_fel[0]))}"
            )
        if process is None:
            raise RuntimeError("runner startades inte")
        if process.returncode != 0:
            städ = redact((stderr or "").strip())[-1500:]
            raise RuntimeError(f"runner exit {process.returncode}: {städ}")
        if not resultat_fil.exists():
            raise RuntimeError("runner skrev ingen resultatfil")
        try:
            resultat = json.loads(resultat_fil.read_text(encoding="utf-8"))
        except ValueError as fel:
            raise RuntimeError(f"resultatfilen är inte JSON: {fel}") from None
        finally:
            resultat_fil.unlink(missing_ok=True)
        return resultat

    @staticmethod
    def _validera_resultat(resultat: object) -> dict:
        if not isinstance(resultat, dict):
            raise RuntimeError("runner-resultatet måste vara ett objekt")
        status = resultat.get("status")
        if status not in ("completed", "failed"):
            raise RuntimeError("runner-resultatet saknar status completed|failed")
        if len(json.dumps(resultat, ensure_ascii=False).encode("utf-8")) > RESULT_MAX_BYTES:
            raise RuntimeError("runner-resultatet överstiger 256 KiB")
        for räknare in ("tokens_in", "tokens_out"):
            värde = resultat.get(räknare, 0)
            if not isinstance(värde, int) or isinstance(värde, bool) or värde < 0:
                raise RuntimeError(f"{räknare} måste vara ett heltal >= 0")
        kostnad = resultat.get("cost_sek")
        if kostnad is not None and (not isinstance(kostnad, (int, float)) or isinstance(kostnad, bool) or kostnad < 0):
            raise RuntimeError("cost_sek måste vara ett tal >= 0")
        return resultat

    def hantera_jobb(self, job: dict) -> None:
        envelope, fel = validera(job, self.config.tillatna_workspaces, self.config.tillatna_profiler)
        if envelope is None:
            LOG.warning("avvisar jobb: %s", fel)
            fence = job.get("fence") if isinstance(job, dict) else None
            job_id = job.get("id") if isinstance(job, dict) else None
            if (isinstance(job_id, str) and isinstance(fence, int)
                    and not isinstance(fence, bool) and fence >= 1):
                try:
                    self.gateway.complete(job_id, fence, "failed", fel=fel)
                except GatewayError as e:
                    LOG.error("kunde inte rapportera avvisat jobb: %s", redact(str(e)))
            return
        state_fil = self._skriv_state(envelope)
        try:
            self.gateway.kor(envelope.job_id, envelope.fence)
            resultat = self._kör_runner(envelope, state_fil)
            resultat = self._validera_resultat(resultat)
            self.gateway.complete(
                envelope.job_id,
                envelope.fence,
                resultat["status"],
                resultat=resultat.get("result") if resultat["status"] == "completed" else None,
                fel=resultat.get("error") if resultat["status"] == "failed" else None,
                tokens_in=resultat.get("tokens_in", 0),
                tokens_out=resultat.get("tokens_out", 0),
                cost_sek=resultat.get("cost_sek"),
            )
            LOG.info("jobb %s %s", envelope.job_id, resultat["status"])
        except GatewayObehorig as fel:
            LOG.error("token nekas under uppdrag: %s. Avbryter.", redact(str(fel)))
            raise SystemExit(3) from None
        except GatewaySparr as fel:
            # T.ex. utgången lease: släpp tillbaka med backoff, någon annan tar det.
            LOG.warning("spärr under körning, frigör: %s", redact(str(fel)))
            self._frigör_säkert(envelope, redact(str(fel))[:500])
        except (GatewayError, TimeoutError, RuntimeError) as fel:
            LOG.warning("jobb misslyckades: %s", redact(str(fel)))
            if envelope.attempts >= envelope.max_attempts:
                self.gateway.complete(envelope.job_id, envelope.fence, "failed", fel=redact(str(fel))[:2000])
            else:
                backoff = min(BACKOFF_BASE_S * (2 ** envelope.attempts), BACKOFF_MAX_S)
                self._frigör_säkert(envelope, redact(str(fel))[:500], backoff)
        finally:
            state_fil.unlink(missing_ok=True)

    def _frigör_säkert(self, envelope: Envelope, anledning: str, backoff: int = 0) -> None:
        try:
            self.gateway.release(envelope.job_id, envelope.fence, anledning, backoff_seconds=backoff)
        except GatewayError as fel:
            LOG.error("kunde inte frigöra %s: %s", envelope.job_id, redact(str(fel)))

    def loop(self, varv: int | None = None) -> None:
        self.aterstall_omstart()
        tom_raknare = 0
        kort = 0
        while not self._stopp and (varv is None or kort < varv):
            kort += 1
            try:
                job = self.gateway.claim(LEASE_SECONDS)
            except GatewayObehorig as fel:
                LOG.error("token nekas av gateway: %s. Avbryter.", redact(str(fel)))
                raise SystemExit(3) from None
            except GatewayError as fel:
                LOG.warning("claim misslyckades: %s", redact(str(fel)))
                time.sleep(min(5 * (tom_raknare + 1), 60))
                tom_raknare += 1
                continue
            if job is None:
                time.sleep(min(5 * (tom_raknare + 1), 60))
                tom_raknare += 1
                continue
            tom_raknare = 0
            self.hantera_jobb(job)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Kains uppdragspoller mot Project Zeus kain-gateway")
    parser.add_argument("--varv", type=int, default=None, help="kör ett antal varv och avsluta (test)")
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(levelname)s %(message)s")
    try:
        config = load_config()
    except ValueError as fel:
        LOG.error("konfiguration: %s", redact(str(fel)))
        return 2
    poller = Poller(config)
    try:
        poller.loop(varv=args.varv)
    except SystemExit as fel:
        return int(fel.code or 0)
    return 0


if __name__ == "__main__":
    sys.exit(main())
