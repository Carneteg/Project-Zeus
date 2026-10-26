"""Kains uppdragspoller (Project Zeus 149).

Loop: claim → validera envelopen fail-closed → kör konfigurerad agentprofil
via fast argv (aldrig någon shell, aldrig uppdragstext som kommando) →
rapportera complete/fail. Efter leverantörsgränsen får ett osäkert utfall
aldrig frigöras för automatisk omkörning.
"""

from __future__ import annotations

import argparse
import json
import logging
import math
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
STATE_VERSION = 2
SAFE_RETRY_PHASES = frozenset({"claimed", "run_authorized"})
UNCERTAIN_COST_PHASES = frozenset({"runner_starting", "provider_boundary", "unknown_cost"})
BLOCKED_EXIT = 4


def _krav_linux() -> None:
    if os.name != "posix" or sys.platform != "linux":
        raise ValueError("Kain kräver Linux/POSIX med isolerade processgrupper och fsync")


@dataclass(frozen=True)
class PollerConfig:
    gateway: Gateway
    tillatna_workspaces: frozenset[str]
    tillatna_profiler: frozenset[str]
    runner: tuple[str, ...]
    spool: Path
    runner_timeout_s: int = RUNNER_TIMEOUT_DEFAULT_S

    def __post_init__(self) -> None:
        _krav_linux()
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
    _krav_linux()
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

    @property
    def health_fil(self) -> Path:
        return self.config.spool.parent / "health.json"

    @staticmethod
    def _skriv_json_atomiskt(fil: Path, data: dict) -> None:
        temp = fil.with_suffix(fil.suffix + ".tmp")
        with temp.open("w", encoding="utf-8") as stream:
            os.chmod(temp, 0o600)
            json.dump(data, stream, ensure_ascii=False, allow_nan=False)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp, fil)
        directory = os.open(fil.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)

    def _skriv_health(self, status: str, *, job_id: str | None = None,
                      felklass: str | None = None, claim_ok: bool = False) -> None:
        """Skriv en sekretessfri lokal heartbeat som kan övervakas utan token."""
        try:
            tidigare: dict = {}
            if self.health_fil.exists():
                data = json.loads(self.health_fil.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    tidigare = data
            nu = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
            health = {
                "schema_version": 1,
                "status": status,
                "updated_at": nu,
                "last_claim_ok_at": nu if claim_ok else tidigare.get("last_claim_ok_at"),
                "active_job_id": job_id,
                "consecutive_claim_failures": (
                    int(tidigare.get("consecutive_claim_failures", 0)) + 1
                    if status == "degraded" else 0
                ),
                "last_error_class": felklass,
            }
            self._skriv_json_atomiskt(self.health_fil, health)
        except (OSError, ValueError, TypeError) as fel:
            LOG.warning("kunde inte skriva health-status: %s", type(fel).__name__)

    def _las_state(self, state_fil: Path) -> dict:
        data = json.loads(state_fil.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise ValueError("state måste vara ett objekt")
        return data

    def _uppdatera_state(self, state_fil: Path, **andringar: object) -> dict:
        state = self._las_state(state_fil)
        state.update(andringar)
        self._skriv_json_atomiskt(state_fil, state)
        return state

    def _rapportera_resultat(self, envelope: Envelope, state_fil: Path,
                             resultat: dict) -> None:
        state = self._las_state(state_fil)
        kvitto = resultat.get("cost_receipt")
        if kvitto is not None and not state.get("receipt_logged"):
            self.gateway.progress(
                envelope.job_id,
                envelope.fence,
                {"type": "cost_receipt", "receipt": kvitto},
            )
            self._uppdatera_state(state_fil, receipt_logged=True)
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

    def _slutfor_okand_kostnad(self, job_id: str, fence: int,
                               anledning: str, state_fil: Path) -> None:
        try:
            self._uppdatera_state(state_fil, phase="unknown_cost")
            self.gateway.complete(
                job_id, fence, "failed",
                fel=("okand_kostnad: extern körning kan ha orsakat kostnad; "
                     + anledning)[:2000],
            )
        except (GatewayError, GatewaySparr, GatewayObehorig, OSError, ValueError) as fel:
            self._skriv_health("blocked", job_id=job_id, felklass=type(fel).__name__)
            raise SystemExit(BLOCKED_EXIT) from None
        state_fil.unlink(missing_ok=True)

    def aterstall_omstart(self) -> None:
        """Återställ utan att någonsin köra om ett möjligt debiterat anrop."""
        for state_fil in sorted(self.config.spool.glob("claim-*.json")):
            state: dict = {}
            try:
                state = self._las_state(state_fil)
                job_id = state["job_id"]
                fence = state["fence"]
                phase = state.get("phase")
                if phase in SAFE_RETRY_PHASES:
                    self.gateway.release(
                        job_id, fence, "omstart före leverantörsgräns", backoff_seconds=0
                    )
                    state_fil.unlink(missing_ok=True)
                    LOG.info("frigjorde %s efter säker omstart", job_id)
                elif phase == "result_ready":
                    resultat = self._validera_resultat(state["resultat"])
                    envelope = Envelope(
                        job_id=job_id,
                        workspace_id=state["workspace_id"],
                        agent_profile=state["agent_profile"],
                        payload={},
                        attempts=int(state["attempts"]),
                        max_attempts=int(state["max_attempts"]),
                        fence=fence,
                    )
                    self._rapportera_resultat(envelope, state_fil, resultat)
                    state_fil.unlink(missing_ok=True)
                    LOG.info("återspelade terminalt resultat för %s", job_id)
                else:
                    self._slutfor_okand_kostnad(
                        job_id, fence, "pollern startade om efter oklar körfas", state_fil
                    )
                    LOG.warning("slutförde %s som okand_kostnad efter omstart", job_id)
            except SystemExit:
                raise
            except (GatewayError, GatewaySparr, GatewayObehorig, KeyError, ValueError, TypeError, OSError) as fel:
                LOG.error("återställning blockerad för %s: %s",
                          state_fil.name, type(fel).__name__)
                self._skriv_health(
                    "blocked",
                    job_id=state.get("job_id"),
                    felklass=type(fel).__name__,
                )
                raise SystemExit(BLOCKED_EXIT) from None

    def _skriv_state(self, envelope: Envelope) -> Path:
        fil = self.config.spool / f"claim-{envelope.job_id}.json"
        self._skriv_json_atomiskt(fil, {
            "state_version": STATE_VERSION,
            "phase": "claimed",
            "job_id": envelope.job_id,
            "workspace_id": envelope.workspace_id,
            "agent_profile": envelope.agent_profile,
            "attempts": envelope.attempts,
            "max_attempts": envelope.max_attempts,
            "fence": envelope.fence,
        })
        return fil

    @staticmethod
    def _stoppa_processgrupp(process: subprocess.Popen[str]) -> bool:
        """Bounded cleanup of the isolated POSIX session, including descendants."""
        failed = False
        for sig, timeout in ((signal.SIGTERM, 2), (signal.SIGKILL, 3)):
            try:
                os.killpg(process.pid, sig)
            except ProcessLookupError:
                pass  # The entire group already exited.
            except OSError:
                failed = True
            try:
                process.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                if sig == signal.SIGKILL:
                    failed = True
            except OSError:
                failed = True
        # SIGKILL is sent even if the leader exited on TERM: descendants may
        # still hold provider connections or inherited stderr pipes open.
        stream = getattr(process, "stderr", None)
        if callable(getattr(stream, "close", None)):
            try:
                stream.close()
            except OSError:
                failed = True
        return not failed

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
            # Persist before Popen: a crash after this point is conservatively
            # treated as a possible provider cost, never as a retryable claim.
            self._uppdatera_state(state_fil, phase="runner_starting")
            process = subprocess.Popen(
                [*self.config.runner, str(envelope_fil)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                shell=False,  # hårt: aldrig någon shell, aldrig uppdragstext som kommando
                text=True,
                start_new_session=True,
            )
            self._uppdatera_state(state_fil, phase="provider_boundary")
            # Positive start evidence only. An absent event after a crash is
            # never proof that Popen or a provider call did not occur.
            self.gateway.progress(envelope.job_id, envelope.fence, {"type": "runner_spawned"})

            def heartbeat_loop() -> None:
                while not stop_heartbeat.wait(HEARTBEAT_INTERVAL_S):
                    try:
                        self.gateway.heartbeat(envelope.job_id, envelope.fence, LEASE_SECONDS)
                    except (GatewayError, GatewaySparr, GatewayObehorig) as fel:
                        heartbeat_fel.append(fel)
                        try:
                            os.killpg(process.pid, signal.SIGKILL)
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
            if heartbeat_fel:
                raise GatewayError("heartbeat misslyckades under körning")
        except subprocess.TimeoutExpired:
            raise TimeoutError(f"runner översteg {self.config.runner_timeout_s} s") from None
        except OSError as fel:
            stage = "runner kunde inte startas" if process is None else "lokalt fel efter runnerstart"
            raise RuntimeError(f"{stage} ({type(fel).__name__})") from None
        finally:
            stop_heartbeat.set()
            if heartbeat_trad is not None:
                heartbeat_trad.join(timeout=5)
            if process is not None and not self._stoppa_processgrupp(process):
                self._skriv_health("blocked", job_id=envelope.job_id,
                                   felklass="RunnerCleanupError")
                raise SystemExit(BLOCKED_EXIT) from None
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
        resultat = dict(resultat)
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
        if kostnad is not None and (
            not isinstance(kostnad, (int, float))
            or isinstance(kostnad, bool)
            or (isinstance(kostnad, float) and not math.isfinite(kostnad))
            or kostnad < 0
        ):
            raise RuntimeError("cost_sek måste vara ett tal >= 0")

        kvitto = resultat.get("cost_receipt")
        verifierat: dict | None = None
        if kostnad is not None and isinstance(kvitto, dict):
            belopp = kvitto.get("amount_sek")
            textfalt = ("provider", "receipt_id", "observed_at")
            if (
                kvitto.get("status") == "verified"
                and isinstance(belopp, (int, float))
                and not isinstance(belopp, bool)
                and math.isfinite(belopp) and belopp >= 0
                and abs(float(belopp) - float(kostnad)) < 0.000001
                and all(isinstance(kvitto.get(f), str) and 0 < len(kvitto[f]) <= 200
                        for f in textfalt)
            ):
                verifierat = {
                    "status": "verified",
                    "provider": kvitto["provider"],
                    "receipt_id": kvitto["receipt_id"],
                    "observed_at": kvitto["observed_at"],
                    "amount_sek": float(belopp),
                }
        if kostnad is not None and verifierat is None:
            # Även explicit 0 är okänd kostnad utan verifierbart kvitto.
            LOG.warning("kostnad utan verifierat kvitto behandlas som okand_kostnad")
            resultat["cost_sek"] = None
            resultat.pop("cost_receipt", None)
        elif verifierat is not None:
            resultat["cost_receipt"] = verifierat
            resultat["cost_sek"] = float(kostnad)
        else:
            resultat.pop("cost_receipt", None)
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
        self._skriv_health("running", job_id=envelope.job_id, claim_ok=True)
        try:
            self.gateway.kor(envelope.job_id, envelope.fence)
            self._uppdatera_state(state_fil, phase="run_authorized")
            resultat = self._validera_resultat(self._kör_runner(envelope, state_fil))
            self._uppdatera_state(state_fil, phase="result_ready", resultat=resultat)
            self._rapportera_resultat(envelope, state_fil, resultat)
            state_fil.unlink(missing_ok=True)
            LOG.info("jobb %s %s", envelope.job_id, resultat["status"])
        except GatewayObehorig as fel:
            LOG.error("token nekas under uppdrag: %s. Avbryter.", redact(str(fel)))
            try:
                before_provider = self._las_state(state_fil).get("phase") in SAFE_RETRY_PHASES
            except (OSError, ValueError):
                before_provider = False
            self._skriv_health("blocked", job_id=envelope.job_id,
                               felklass=type(fel).__name__)
            raise SystemExit(3 if before_provider else BLOCKED_EXIT) from None
        except GatewaySparr as fel:
            phase = self._las_state(state_fil).get("phase")
            if phase in SAFE_RETRY_PHASES:
                LOG.warning("spärr före leverantörsgräns, frigör: %s", redact(str(fel)))
                if self._frigör_säkert(envelope, redact(str(fel))[:500]):
                    state_fil.unlink(missing_ok=True)
            else:
                LOG.error("spärr efter leverantörsgräns; stoppar för avstämning")
                self._skriv_health("blocked", job_id=envelope.job_id,
                                   felklass=type(fel).__name__)
                raise SystemExit(BLOCKED_EXIT) from None
        except (GatewayError, TimeoutError, RuntimeError, OSError, ValueError) as fel:
            phase = self._las_state(state_fil).get("phase")
            LOG.warning("jobb misslyckades i fas %s: %s", phase, redact(str(fel)))
            if phase in SAFE_RETRY_PHASES:
                if envelope.attempts >= envelope.max_attempts:
                    self.gateway.complete(
                        envelope.job_id, envelope.fence, "failed",
                        fel=redact(str(fel))[:2000],
                    )
                    state_fil.unlink(missing_ok=True)
                else:
                    backoff = min(BACKOFF_BASE_S * (2 ** envelope.attempts), BACKOFF_MAX_S)
                    if self._frigör_säkert(
                        envelope, redact(str(fel))[:500], backoff
                    ):
                        state_fil.unlink(missing_ok=True)
            elif phase == "result_ready":
                self._skriv_health("blocked", job_id=envelope.job_id,
                                   felklass=type(fel).__name__)
                raise SystemExit(BLOCKED_EXIT) from None
            else:
                self._slutfor_okand_kostnad(
                    envelope.job_id, envelope.fence, redact(str(fel))[:1500], state_fil
                )
        finally:
            if not self._stopp and not state_fil.exists():
                self._skriv_health("idle", claim_ok=True)

    def _frigör_säkert(self, envelope: Envelope, anledning: str,
                       backoff: int = 0) -> bool:
        try:
            self.gateway.release(
                envelope.job_id, envelope.fence, anledning, backoff_seconds=backoff
            )
            return True
        except GatewayError as fel:
            LOG.error("kunde inte frigöra %s: %s", envelope.job_id, redact(str(fel)))
            return False

    def loop(self, varv: int | None = None) -> None:
        self._skriv_health("starting")
        self.aterstall_omstart()
        self._skriv_health("idle")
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
                self._skriv_health("degraded", felklass=type(fel).__name__)
                time.sleep(min(5 * (tom_raknare + 1), 60))
                tom_raknare += 1
                continue
            if job is None:
                self._skriv_health("idle", claim_ok=True)
                time.sleep(min(5 * (tom_raknare + 1), 60))
                tom_raknare += 1
                continue
            tom_raknare = 0
            self.hantera_jobb(job)
        self._skriv_health("stopped")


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

