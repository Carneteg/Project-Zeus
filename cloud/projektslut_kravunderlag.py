"""Prepare immutable project-review inputs using only registered GitHub and Vercel reads."""
from dataclasses import asdict
import os

from cloud import projekt_publiceringsbevis
from cloud.production_release import ProductionReleaseError, ProductionReleaseObserver
from cloud.projektslut_granskning import FIELDS, TRANSIENT
from cloud.projektslut_prov import TOKEN

SOURCE = "projektslut_kravunderlag"
READ = "zeus_projektslut_kravunderlag_hamta_397"
SAVE = "zeus_projektslut_kravunderlag_spara_397"
WAIT = "zeus_projektslut_kravunderlag_vanta_397"
APP_ID = "ZEUS_BYGGARE_APP_ID"
APP_KEY = "ZEUS_BYGGARE_APP_KEY"
GIT_TRANSIENT = frozenset({"repo_read_unavailable", "github_read_inconclusive"})


def available(env=None):
    if env is None:
        env = os.environ
    return all(env.get(key, "").strip() for key in (TOKEN, APP_ID, APP_KEY))


def run_bound_task(rpc, task, worker_id, *, observer=ProductionReleaseObserver,
                   read_git=projekt_publiceringsbevis.observe, env=None):
    if env is None:
        env = os.environ
    args = {"p_task": task["id"], "p_worker": worker_id, "p_claimed_at": task["claimed_at"]}

    def wait(reason):
        return rpc(WAIT, args | {"p_reason": reason})

    bound = rpc(READ, args)
    code = bound["code"]
    if code in {"stale", "busy", "byggproveniens_saknas"}:
        return wait(code)
    if code != "ready":
        return bound

    family_digest = bound["byggproveniens_digest"]
    release = bound["release"]
    underlag = bound["underlag"]
    try:
        checker = observer(token=env.get(TOKEN, ""), **{field: release[field] for field in FIELDS[:5]})
        before = checker.observe()
        selection = {field: getattr(before, field) for field in FIELDS}
        if selection != {field: release[field] for field in FIELDS}:
            return wait("release_changed")
    except ProductionReleaseError as exc:
        return wait("release_unavailable" if exc.code in TRANSIENT else "release_changed")

    try:
        observed = read_git(underlag["repo"], underlag["repo_id"], underlag["orderkvitton"],
                            underlag["slutlig_mergad_sha"], app_id=env.get(APP_ID, ""),
                            app_key=env.get(APP_KEY, ""), include_code_input=True)
    except projekt_publiceringsbevis.PublicationError as exc:
        return wait("git_unavailable" if str(exc) in GIT_TRANSIENT else "invalid_git")
    if observed.code_review_input is None or observed.code_review_input_error is not None:
        return wait("git_unavailable" if observed.code_review_input_error in GIT_TRANSIENT else "invalid_git")

    try:
        checker.recheck(before)
    except ProductionReleaseError as exc:
        return wait("release_unavailable" if exc.code in TRANSIENT else "release_changed")

    git = asdict(observed.observation)
    git["order_merges"] = git.pop("orders")
    evidence = args | {"p_release": selection, "p_git": git | asdict(observed.code_review_input),
                       "p_byggproveniens_digest": family_digest}
    try:
        result = rpc(SAVE, evidence)
    except Exception:
        # The exact claim can replay a committed receipt after a lost response.
        result = rpc(SAVE, evidence)
    if result["code"] in {"stale", "busy", "invalid_git", "invalid_release",
                            "byggproveniens_saknas", "byggproveniens_andrad"}:
        return wait("release_changed" if result["code"] == "invalid_release" else result["code"])
    return result
