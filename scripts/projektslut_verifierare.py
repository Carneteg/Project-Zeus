#!/usr/bin/env python3
"""Kör högst ett befintligt 390-ärende med den ordinarie tjänsterollen. Inget projekt aktiveras."""
import argparse
from functools import partial
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
from uuid import UUID, uuid4

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud import elpriskollen_receipt, projektslut_prov
from cloud.elpriskollen_source import PROBE_CONTAINER
from cloud.production_release import ProductionObservation, ProductionReleaseObserver
from cloud.sandlada import remove_container
from scripts.elpriskollen_helhetsprov import _now
from scripts.projekt_releaseobservation import publiceringsprov
from scripts.publiceringsgrind import egna_betallankar

GET = "zeus_projektslut_hamta_392"
WAKE_RECEIVER = "zeus_besok_prov_ateruppta_393"
RENEW = "zeus_projektslut_fornya_392"
REPORT = "zeus_projektslut_rapportera_392"
MAX_BYTES = 64000


def _uuid(value):
    try:
        return isinstance(value, str) and str(UUID(value)) == value
    except ValueError:
        return False


def _child(receipt=False):
    data = sys.stdin.buffer.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        return 2
    case = json.loads(data)
    if receipt:
        print(json.dumps({"sent": elpriskollen_receipt.probe_native_beacon(case["deployment_url"], case["marker"])}))
        return 0
    result = projektslut_prov.run_case(case["underlag"], Path(case["checkout"]), case["team_id"],
                                      signatur=case["signatur"], profile=case["profile"], receipt_scope=True, grind=publiceringsprov,
                                      projektkrav=case["projektkrav"])
    print(json.dumps(result, ensure_ascii=False))
    return 0


def _stop(process):
    # All four trusted observer/probe commands are descendants of a separate POSIX session.
    # This also stops in-flight reads when the mandate is revoked or another worker has the lease.
    try:
        os.killpg(process.pid, signal.SIGTERM)
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        pass
    except ProcessLookupError:
        return
    # The session leader can exit before a descendant that ignored SIGTERM.
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    process.wait(timeout=5)


def _execute_child(payload, mode, env, renew):
    with tempfile.TemporaryFile() as output, tempfile.TemporaryFile() as input_file:
        input_file.write(json.dumps(payload).encode())
        input_file.seek(0)
        process = subprocess.Popen([sys.executable, str(Path(__file__).resolve()), mode],
            stdin=input_file, stdout=output, stderr=subprocess.DEVNULL, env=env, start_new_session=True)
        try:
            while True:
                try:
                    code = process.wait(timeout=45)
                    break
                except subprocess.TimeoutExpired:
                    if not renew():
                        return None
            if code:
                raise ValueError("probe failed")
            output.seek(0)
            raw = output.read(MAX_BYTES + 1)
            if len(raw) > MAX_BYTES:
                raise ValueError("oversized probe report")
            value = json.loads(raw)
            if not isinstance(value, dict):
                raise ValueError("probe report missing")
            return value
        finally:
            if process.poll() is None:
                _stop(process)


def execute(case, checkout, team_id, renew, *, profile=None, projektkrav=None):
    payload = {"projektkrav": projektkrav, "underlag": case["underlag"], "signatur": case["signatur"],
               "team_id": team_id, "checkout": str(checkout),
               "profile": str(profile.resolve()) if profile is not None else None}
    # Neither the Supabase session nor its key is accessible to this subtree.
    env = {key: os.environ[key] for key in (*projektslut_prov.PROV_MILJO, projektslut_prov.TOKEN,
        "ZEUS_STRATEGIER", "ZEUS_AVSANDARE", "ZEUS_KVITTON", "ZEUS_STRATEGIER_JSON") if key in os.environ}
    container_name = 'zeus-elprisprov-' + uuid4().hex
    env[PROBE_CONTAINER] = container_name
    try:
        return _execute_child(payload, "--probe-child", env, renew)
    finally:
        # Docker is outside the process group and may outlive the local probe.
        cleanup_env = {key: value for key, value in env.items() if key != projektslut_prov.TOKEN}
        remove_container(container_name, run=partial(subprocess.run, env=cleanup_env))


def _with_receiver(report, observation, token, rpc, renew):
    expected = ProductionObservation(**observation)
    observer = ProductionReleaseObserver(
        token=os.environ.get(projektslut_prov.TOKEN, ""), alias=expected.alias, team_id=expected.team_id,
        project_id=expected.project_id, repo_id=expected.repo_id, sha=expected.sha,
    )

    def browser(deployment_url, marker):
        env = {key: os.environ[key] for key in projektslut_prov.PROV_MILJO if key in os.environ}
        value = _execute_child({"deployment_url": deployment_url, "marker": marker},
                               "--probe-receipt-child", env, renew)
        return None if value is None else value.get("sent") is True

    return elpriskollen_receipt.verify_receiver(report, expected, token, rpc, browser, observer, _now)


def once(project, checkout, team_id, rpc, *, probe=execute):
    # APIs in this package presently cover the five owner-approved Elpriskollen criteria.
    if project != projektslut_prov.PROJECT_ID:
        return {"code": "projektadapter_saknas"}
    scope = {"p_projekt": project}
    case = rpc(GET, scope)
    if isinstance(case, dict) and case.get("code") == "busy":
        try:
            wake = rpc(WAKE_RECEIVER, scope)
        except Exception:
            wake = None
        if isinstance(wake, dict) and wake.get("code") == "reopened":
            case = rpc(GET, scope)
    if not isinstance(case, dict) or case.get("code") not in {"idle", "busy", "claimed"}:
        raise ValueError("invalid claim response")
    if case["code"] != "claimed":
        return {"code": case["code"]}
    if (case.get("project_id") != project or not _uuid(case.get("arende_id")) or not _uuid(case.get("lease"))
            or not isinstance(case.get("underlag"), dict) or not isinstance(case.get("signatur"), str)):
        raise ValueError("unbound claim")
    token = {"p_arende": case["arende_id"], "p_lease": case["lease"]}

    def renew():
        result = rpc(RENEW, token)
        return isinstance(result, dict) and result.get("code") == "renewed"

    if not renew():
        return {"code": "lost"}
    try:
        registered_team = case.get("team_id")
        if not registered_team or (team_id is not None and team_id != registered_team):
            report = {"code": "vercel_team_saknas", "fynd": [], "release": None,
                      "bindning": None, "nasta": "Kontrollera projektets registrerade Vercel-team inför nytt prov."}
        else:
            report = probe(case, checkout, registered_team, renew)
    except (OSError, ValueError, subprocess.SubprocessError):
        report = {"code": "provkorning_ofullstandig", "fynd": [], "release": None,
                  "bindning": None, "nasta": "Kontrollera provkörarens miljö och pröva samma aktuella ärende igen."}
    if report is None:
        return {"code":"lost"}
    if "_mottagarscope" in report:
        report = dict(report)
        observation = report.pop("_mottagarscope")
        if not renew():
            return {"code":"lost"}
        try:
            report = _with_receiver(report, observation, token, rpc, renew)
        except Exception:
            # Behåll det ursprungliga K4-hindret när en separat kontroll saknas.
            pass
        if report is None:
            return {"code":"lost"}
    args = token | {"p_rapport": report}
    # A transport error can follow a committed transaction. Repeating the same token/report is idempotent.
    try:
        saved = rpc(REPORT, args)
    except Exception:
        saved = rpc(REPORT, args)
    if not isinstance(saved, dict) or saved.get("code") not in {"recorded","already_recorded","lost"}:
        raise ValueError("invalid report response")
    result = {"code": saved["code"], "arende_id": case["arende_id"]}
    if saved["code"] != "lost":
        result["utfall"] = report["code"]
    return result


def main(argv=None):
    if argv == ["--probe-child"]:
        return _child()
    if argv == ["--probe-receipt-child"]:
        return _child(receipt=True)
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--projekt", required=True, help="Registrerat projekt-ID för en redan aktiv 390-pilot")
    parser.add_argument("--checkout", required=True, type=Path, help="Betrodd ren checkout från projektets registrerade repo")
    parser.add_argument("--profile", type=Path, help="Valfri betrodd DOM-profil för exakt publicerad Git-revision")
    parser.add_argument("--team-id", help="Valfri extra kontroll mot registrerat Vercel-team")
    args = parser.parse_args(argv)
    try:
        if args.projekt != projektslut_prov.PROJECT_ID:
            result = {"code":"projektadapter_saknas"}
        else:
            from supabase import create_client
            client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
            def prova(case, checkout, team, renew):
                krav = client.rpc('zeus_projektslut_krav_466', {'p_projekt': args.projekt}).execute().data
                if not isinstance(krav, dict) or krav.get('projekt') != args.projekt:
                    raise ValueError('Projektklass saknas')
                krav = krav | {'egna_betallankar': egna_betallankar(client, args.projekt)}
                return execute(case, checkout, team, renew, profile=args.profile, projektkrav=krav)
            result = once(args.projekt, args.checkout, args.team_id,
                          lambda name, data: client.rpc(name, data).execute().data,
                          probe=prova)
    except Exception:
        result = {"code":"verifieringsarbetare_otillganglig"}
    print(json.dumps(result, ensure_ascii=False))
    return 0 if result["code"] in {"idle","busy","recorded","already_recorded"} else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
