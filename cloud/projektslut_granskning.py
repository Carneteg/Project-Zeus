"""Separate, read-only review of the production release recorded by 392/393."""
from dataclasses import asdict
import os

from cloud.production_release import ProductionReleaseError, ProductionReleaseObserver
from cloud.projektslut_prov import TOKEN

SOURCE = "projektslut_granskning"
READ = "zeus_projektslut_granskning_hamta_394"
SAVE = "zeus_projektslut_granskning_spara_394"
WAIT = "zeus_projektslut_granskning_vanta_394"
FIELDS = ("alias", "team_id", "project_id", "repo_id", "sha", "deployment_id", "deployment_url")
TRANSIENT = frozenset({"provider_failed", "alias_unavailable", "deployment_unavailable", "rolling_release_unavailable"})


def available(env=None):
    if env is None:
        env = os.environ
    return bool(env.get(TOKEN, "").strip())


def run_bound_task(rpc, task, worker_id, *, observer=ProductionReleaseObserver, env=None):
    """Observe the registered release afresh, with no model or project-write tools."""
    if env is None:
        env = os.environ
    args = {"p_task": task["id"], "p_worker": worker_id, "p_claimed_at": task["claimed_at"]}
    bound = rpc(READ, args)
    if bound["code"] == "busy":
        return rpc(WAIT, args | {"p_reason": "bindning_upptagen"})
    if bound["code"] == "stale":
        return rpc(WAIT, args | {"p_reason": "bindning_inaktuell"})
    if bound["code"] != "ready":
        return bound

    release = bound["release"]
    scope = {field: release[field] for field in FIELDS[:5]}
    try:
        # The provider must supply the actual fix point. Never feed an earlier
        # report or a browser claim back into the storage endpoint.
        observation = observer(token=env.get(TOKEN, ""), **scope).observe()
    except ProductionReleaseError as exc:
        reason = "release_tillfalligt_otillganglig" if exc.code in TRANSIENT else "release_ej_styrkt"
        return rpc(WAIT, args | {"p_reason": reason})
    fresh = asdict(observation)
    request = args | {"p_observation": {field: fresh[field] for field in FIELDS}}
    try:
        result = rpc(SAVE, request)
    except Exception:
        # A committed review whose response was lost must never create a second result.
        result = rpc(SAVE, request)
    if result["code"] in {"stale", "busy", "invalid_observation"}:
        reason = {
            "stale": "bindning_inaktuell", "busy": "bindning_upptagen",
            "invalid_observation": "release_ej_styrkt",
        }[result["code"]]
        return rpc(WAIT, args | {"p_reason": reason})
    return result
