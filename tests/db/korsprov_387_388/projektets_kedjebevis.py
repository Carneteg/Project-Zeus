# Kastbart sakprov: faktiskt sparat underlag, utbytta externa GitHub-svar.
import json
import sys

sys.path.insert(0, sys.argv[1])
from cloud import projekt_publiceringsbevis as proof


case = json.load(sys.stdin)
underlag = case["underlag"]
release = case["release"]
if case["granskning"] != "release_styrkt" or case["har_143"]:
    raise SystemExit("Väntat avgränsat 394-arbetskvitto före 143")
if release["sha"] != underlag["slutlig_mergad_sha"] or str(release["repo_id"]) != str(underlag["repo_id"]):
    raise SystemExit("Release och faktiskt ärende pekar på olika scope")
repo, repo_id = underlag["repo"], int(underlag["repo_id"])
prefix = f"/repos/{repo}"
rows = {prefix: {"id": repo_id, "full_name": repo, "fork": False, "default_branch": "main"}}
for order in underlag["orderkvitton"]:
    rows[f'{prefix}/pulls/{order["pr_nummer"]}'] = {
        "number": order["pr_nummer"], "merged": True, "merge_commit_sha": order["mergad_sha"],
        "head": {"repo": {"id": repo_id}, "sha": order["head_sha"]},
        "base": {"repo": {"id": repo_id}, "ref": "main"},
    }
    rows[f'{prefix}/commits/{order["mergad_sha"]}'] = {
        "sha": order["mergad_sha"], "parents": [{"sha": order["last_commit"]}],
    }


def get(host, path, headers, limit, *, method):
    if host != "api.github.com" or method != "GET" or not path.startswith(prefix):
        raise SystemExit("Oväntad scope eller skrivväg")
    return 200, json.dumps(rows[path])


args = {"app_id": "1", "app_key": "kastbar-fixture", "request": get,
        "token_factory": lambda *_args, **_kwargs: "kastbar-fixture"}
observed = proof.observe(repo, repo_id, underlag["orderkvitton"], release["sha"], **args)
if observed.released_sha != release["sha"] or len(observed.orders) != len(underlag["orderkvitton"]):
    raise SystemExit("Läsporten följde inte samma sparade kvittokedja")
terminal = observed.orders[-1]
rows[f"{prefix}/commits/{terminal.merge}"]["parents"].append({"sha": "c" * 40})
try:
    proof.observe(repo, repo_id, underlag["orderkvitton"], release["sha"], **args)
except proof.PublicationError as error:
    if str(error) != "commit_parent_binding_changed":
        raise
else:
    raise SystemExit("Felaktig merge fick passera")
print(f"C7: samma sparade 390-ärende med {len(observed.orders)} riktiga lokala 376-kvitton, 393-mottagning och 394-releasekvitto följde 1234:s GitHub-läsport. Felaktig merge nekades. GitHub-svaren var fixturer. 143 väntar.")
