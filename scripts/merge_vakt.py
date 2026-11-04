"""Mergevakten (217): rapporterar varje push till main till databasen.

Körs av .github/workflows/zeus-merge-vakt.yml vid varje push till main. Skriptet slår upp vilken PR
commiten (GITHUB_SHA) hör till (GitHub /commits/{sha}/pulls), vem som mergade den (merged_by) och
rapporterar sha, PR-nummer och login med zeus_merge_rapportera. Databasen (zeus_merge_vakt, pg_cron var
tionde minut) prövar sedan om mergen gick via verkställaren (en fråga merge_pr med status verkstalld) och
lägger annars en fråga i beslutskön. En push utan PR rapporteras utan PR-nummer och ger också en fråga.

Skriptet bedömer ingenting själv och ändrar ingenting i GitHub. Går uppslaget i GitHub inte att göra
rapporteras inget (då vore varje fel ett falskt larm om en push utan PR); körningen blir röd i stället.
Nycklarna loggas aldrig.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
SHA = re.compile(r"^[0-9a-f]{40}$")


def _req(url, method="GET", headers=None, body=None):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"message": raw.decode("utf-8", "replace")[:300]}


class GitHub:
    def __init__(self, token):
        self.h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                  "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-merge-vakt"}

    def get(self, path):
        return _req("https://api.github.com/repos/" + REPO + path, headers=self.h)


class Zeus:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.h = {"apikey": key, "Authorization": "Bearer " + key}

    def rapportera(self, sha, pr, merged_by):
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_merge_rapportera", "POST", self.h,
                          {"p_sha": sha, "p_pr": pr, "p_merged_by": merged_by})
        if code != 200:
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("mergen kunde inte rapporteras (HTTP %s): %s" % (code, msg))
        return svar


def hitta_pr(gh, sha):
    """(PR-nummer, merged_by) för commiten på main, eller (None, None) för en push utan PR."""
    code, prs = gh.get("/commits/" + sha + "/pulls")
    if code != 200 or not isinstance(prs, list):
        raise RuntimeError("PR:en för %s kunde inte slås upp (HTTP %s)" % (sha[:7], code))
    mergade = [p for p in prs if p.get("merged_at") and (p.get("base") or {}).get("ref") == "main"]
    exakt = [p for p in mergade if p.get("merge_commit_sha") == sha]
    val = (exakt or mergade or [None])[0]
    if val is None:
        return None, None
    nr = int(val["number"])
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200 or not isinstance(pr, dict):
        raise RuntimeError("PR #%d kunde inte läsas (HTTP %s)" % (nr, code))
    return nr, ((pr.get("merged_by") or {}).get("login") or None)


def kor(gh, zeus, sha):
    sha = (sha or "").strip().lower()
    if not SHA.match(sha):
        raise RuntimeError("GITHUB_SHA saknas eller är ogiltig")
    nr, login = hitta_pr(gh, sha)
    zeus.rapportera(sha, nr, login)
    if nr is None:
        return "%s: push utan PR rapporterad" % sha[:7]
    return "%s: PR #%d (mergad av %s) rapporterad" % (sha[:7], nr, login or "okänd")


def main():
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    try:
        print(kor(gh, zeus, os.environ.get("GITHUB_SHA", "")))
    except Exception as e:
        print("mergevakten: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
