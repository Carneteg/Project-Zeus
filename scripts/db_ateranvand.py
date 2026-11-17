#!/usr/bin/env python3
"""Alternativ C (Tobias 2026-11-17): DB-jobbet på main återanvänder PR-körningens gröna resultat för exakt samma träd.

Körs bara vid push till main (kontrakt.yml, första steget i båda DB-delarna). Läser bara: GitHub API med
workflowens token (actions: read, contents: read). Skriver aldrig något i GitHub.

Bevis, i den här ordningen. Allt måste hålla, annars körs hela kedjan (fail-closed):
1. Den utcheckade commiten är exakt github.sha, och dess träd läses ur git.
2. En artifact med namnet kontrakt-db-trad-<träd> finns. PR-körningens samlingsjobb laddar upp den bara när båda
   DB-delarna var gröna och PR-mergens träd var lika med PR-headens träd.
3. Artifactens körning är Kontrakt (.github/workflows/kontrakt.yml), händelsen pull_request, i det här repot (ingen
   fork), avslutad och grön i sitt senaste försök.
4. PR-headen som körningen gällde har exakt samma träd (git/commits). Det binder artifacten till innehållet: en annan
   PR kan inte låna ett namn för ett träd den inte själv har.
5. Körningens jobb (senaste försöket): båda DB-delarna och samlingsjobbet slutade med success.

Ett fel i ett API-anrop, ett oväntat svar eller ett undantag ger "nej" och hela kedjan. Enda undantaget: ett HTTP- eller
nätverksfel (urllib.error.HTTPError/URLError) när en enskild artifact prövas ger "nej" för just den artifacten, och
nästa prövas (till exempel en raderad körning som ger 404). Artifacts läses sida för sida (högst SIDOR); ett fel på
en sida ger hela kedjan. Skriptet slutar alltid med exit 0; bara raden ateranvand=ja i GITHUB_OUTPUT hoppar över
kedjan.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.github.com"
WORKFLOW = ".github/workflows/kontrakt.yml"
ARTIFACT = "kontrakt-db-trad-"
# Jobbnamnen i kontrakt.yml (tests/test_db_delning.py håller dem lika).
DEL1 = "DB-kedjan, del 1 av 2"
DEL2 = "DB-kedjan, del 2 av 2"
SAMLING = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
SHA = re.compile(r"^[0-9a-f]{40}$")
REPO = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
PER_SIDA = 100
SIDOR = 10


class Nej(Exception):
    """Beviset håller inte; hela kedjan körs."""


def hamta(token, path, get=None):
    """GET mot API:t. get kan bytas i proven."""
    if get is not None:
        return get(path)
    req = urllib.request.Request(API + path, headers={
        "Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-kontrakt-db-ateranvand"})
    with urllib.request.urlopen(req, timeout=20) as svar:
        if svar.status != 200:
            raise Nej("HTTP %s för %s" % (svar.status, path))
        return json.loads(svar.read().decode("utf-8"))


def lokalt_trad(sha, git=None):
    """Trädet för den utcheckade commiten; HEAD måste vara exakt sha."""
    if git is None:
        def git(*a):
            return subprocess.run(("git",) + a, check=True, capture_output=True, text=True).stdout.strip()
    head = git("rev-parse", "HEAD")
    if head != sha:
        raise Nej("utcheckad commit %s är inte %s" % (head, sha))
    trad = git("rev-parse", "HEAD^{tree}")
    if not SHA.fullmatch(trad or ""):
        raise Nej("ogiltigt träd")
    return trad


def bevisa(repo, sha, trad, get):
    """Länken till PR-körningen som bevisar samma träd och grönt DB-jobb, annars Nej."""
    if not REPO.fullmatch(repo or "") or not SHA.fullmatch(sha or "") or not SHA.fullmatch(trad or ""):
        raise Nej("ogiltig indata")
    namn = ARTIFACT + trad
    skal = []
    for sida in range(1, SIDOR + 1):
        # Ett fel eller ett oväntat svar på en sida går vidare som undantag: hela kedjan.
        path = "/repos/%s/actions/artifacts?per_page=%d&name=%s" % (repo, PER_SIDA, urllib.parse.quote(namn))
        svar = get(path if sida == 1 else path + "&page=%d" % sida)
        artifacts = svar.get("artifacts") if isinstance(svar, dict) else None
        if not isinstance(artifacts, list):
            raise Nej("artifacts (sidan %d) gick inte att läsa" % sida)
        if sida == 1 and not artifacts:
            raise Nej("ingen PR-körning har sparat beviset för trädet %s" % trad)
        for a in artifacts:
            try:
                return _en(repo, trad, namn, a, get)
            except Nej as e:
                skal.append(str(e))
            except (urllib.error.HTTPError, urllib.error.URLError) as e:
                # Bara den här artifacten faller (till exempel en raderad körning); nästa prövas.
                skal.append("API-fel för en artifact: %s" % type(e).__name__)
        if len(artifacts) < PER_SIDA:
            break
    raise Nej("; ".join(skal[:5]) or "inget bevis")


def _en(repo, trad, namn, a, get):
    if not isinstance(a, dict) or a.get("name") != namn or a.get("expired") is not False:
        raise Nej("artifacten är inte giltig")
    wr = a.get("workflow_run") or {}
    run_id = wr.get("id")
    if type(run_id) is not int or run_id <= 0:
        raise Nej("artifacten saknar körning")
    run = get("/repos/%s/actions/runs/%d" % (repo, run_id))
    if not isinstance(run, dict) or run.get("id") != run_id:
        raise Nej("körningen %s gick inte att läsa" % run_id)
    if run.get("path") != WORKFLOW or run.get("event") != "pull_request":
        raise Nej("körningen %d är inte Kontrakt på en pull request" % run_id)
    if (run.get("repository") or {}).get("full_name") != repo \
            or (run.get("head_repository") or {}).get("full_name") != repo:
        raise Nej("körningen %d kommer från ett annat repo" % run_id)
    if run.get("status") != "completed" or run.get("conclusion") != "success":
        raise Nej("körningen %d är inte grön" % run_id)
    head = run.get("head_sha")
    if not SHA.fullmatch(head or ""):
        raise Nej("körningen %d saknar head" % run_id)
    commit = get("/repos/%s/git/commits/%s" % (repo, head))
    if not isinstance(commit, dict) or commit.get("sha") != head or (commit.get("tree") or {}).get("sha") != trad:
        raise Nej("PR-headen %s har ett annat träd" % head)
    jobb = get("/repos/%s/actions/runs/%d/jobs?filter=latest&per_page=100" % (repo, run_id))
    lista = jobb.get("jobs") if isinstance(jobb, dict) else None
    if not isinstance(lista, list):
        raise Nej("jobben i körningen %d gick inte att läsa" % run_id)
    for krav in (DEL1, DEL2, SAMLING):
        traffar = [j for j in lista if isinstance(j, dict) and j.get("name") == krav]
        if len(traffar) != 1 or traffar[0].get("status") != "completed" or traffar[0].get("conclusion") != "success":
            raise Nej("jobbet \"%s\" i körningen %d är inte grönt" % (krav, run_id))
    url = run.get("html_url")
    if not isinstance(url, str) or url != "https://github.com/%s/actions/runs/%d" % (repo, run_id):
        raise Nej("körningen %d saknar länk" % run_id)
    return url


def main(argv=None, get=None, git=None):
    p = argparse.ArgumentParser()
    p.add_argument("--repo", required=True)
    p.add_argument("--sha", required=True)
    p.add_argument("--utfil", required=True, help="GITHUB_OUTPUT")
    a = p.parse_args(argv)
    token = os.environ.get("GH_TOKEN", "")
    ut = {"ateranvand": "nej", "korning": ""}
    try:
        if get is None:
            if not token:
                raise Nej("ingen token")
            def get(path):
                return hamta(token, path)
        trad = lokalt_trad(a.sha, git)
        url = bevisa(a.repo, a.sha, trad, get)
        ut = {"ateranvand": "ja", "korning": url}
        print("återanvänder PR-körningen %s: samma träd %s, båda DB-delarna gröna" % (url, trad))
    except Exception as e:  # fail-closed: allt annat än ett fullständigt bevis ger hela kedjan
        print("hela kedjan körs: %s" % (e if isinstance(e, Nej) else type(e).__name__ + ": " + str(e)))
        ut = {"ateranvand": "nej", "korning": ""}
    with open(a.utfil, "a", encoding="utf-8") as f:
        for k, v in ut.items():
            f.write("%s=%s\n" % (k, v))
    return 0


if __name__ == "__main__":
    sys.exit(main())
