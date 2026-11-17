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
6. Ändringen styr inte hur DB-proven körs (Qodo på #883, High): main-commiten har exakt en förälder (squash), och
   ingen fil som PR-headen ändrar mot den föräldern (GET /compare/{förälder}...{head}, status ahead eller identical,
   högst 299 filer, också det gamla namnet vid en flytt) är skyddad (skyddad() nedan). Annars kunde en PR göra
   DB-stegen till no-op bara vid pull_request och få dem hoppade vid push, med samma träd.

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

# Skyddat: allt som DB-jobben kör som kod och allt som DB-proven läser direkt. Bara kod kan bete sig olika vid
# pull_request och push (samma träd i båda körningarna); en ändrad datafil som oförändrad kod läser ger samma utfall.
#   .github/      workflowen, jobbens villkor, tjänstebilden (postgres:16) och eventuella lokala actions.
#   supabase/     migrationer och rollback körs med psql på runnern; psql-metakommandon (\getenv, \if, \!) kan läsa
#                 miljön och köra skal. Hela mappen, inte bara migrations/: billigt och utan gränsfall.
#   tests/db/     selftest.sh, delning.txt, proven och deras hjälpfiler.
#   tests/fixtures/  läses av proven.
#   scripts/      db_ateranvand.py, isolerat_prov.py, driftpaket/ (\ir i proven) och moduler som workern importerar.
#   *.py *.sh *.sql var som helst: DB-kedjan kör tests/db/projektanalys_grind_319.py, som importerar
#                 tests/test_board_os.py och därmed worker_v1_2.py, desktop_agent_v1_2.py, safety_v2.py och deras
#                 importer (rotmodulerna, cloud/, scripts/), med tests/ först i sys.path, så en ny fil var som helst
#                 kan bli en importerad modul. Skript och SQL kan på samma sätt nås via \ir eller sh.
SKYDDADE_MAPPAR = (".github/", "supabase/", "tests/db/", "tests/fixtures/", "scripts/")
SKYDDADE_ANDELSER = (".py", ".sh", ".sql")
MAX_FILER = 300   # compare listar högst 300 filer; en lista med 300 kan vara avkortad


def skyddad(path):
    """Sant när filen styr hur DB-proven körs (eller när sökvägen inte går att pröva)."""
    if not isinstance(path, str) or not path or path != path.strip() or "\\" in path:
        return True
    p = path.lower()
    return p.startswith(SKYDDADE_MAPPAR) or p.endswith(SKYDDADE_ANDELSER)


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
                return _en(repo, sha, trad, namn, a, get)
            except Nej as e:
                skal.append(str(e))
            except (urllib.error.HTTPError, urllib.error.URLError) as e:
                # Bara den här artifacten faller (till exempel en raderad körning); nästa prövas.
                skal.append("API-fel för en artifact: %s" % type(e).__name__)
        if len(artifacts) < PER_SIDA:
            break
    raise Nej("; ".join(skal[:5]) or "inget bevis")


def _forandring(repo, sha, head, get):
    """Nej om main-commiten inte är en squash med en förälder, om fillistan mellan föräldern och PR-headen inte kan
    läsas helt, eller om en skyddad fil ändras."""
    commit = get("/repos/%s/git/commits/%s" % (repo, sha))
    foraldrar = commit.get("parents") if isinstance(commit, dict) and commit.get("sha") == sha else None
    if not isinstance(foraldrar, list) or len(foraldrar) != 1 or not isinstance(foraldrar[0], dict) \
            or not SHA.fullmatch(str(foraldrar[0].get("sha"))):
        raise Nej("main-commiten %s har inte exakt en förälder" % sha[:7])
    bas = foraldrar[0]["sha"]
    jfr = get("/repos/%s/compare/%s...%s" % (repo, bas, head))
    filer = jfr.get("files") if isinstance(jfr, dict) else None
    if not isinstance(jfr, dict) or jfr.get("status") not in ("ahead", "identical") or not isinstance(filer, list):
        raise Nej("ändringen mellan %s och %s gick inte att läsa" % (bas[:7], head[:7]))
    if len(filer) >= MAX_FILER:
        raise Nej("ändringen har %d filer eller fler; listan kan vara avkortad" % MAX_FILER)
    traffar = []
    for f in filer:
        if not isinstance(f, dict):
            raise Nej("oväntad filpost i ändringen")
        for nyckel in ("filename", "previous_filename"):
            if nyckel in f and skyddad(f[nyckel]):
                traffar.append(str(f[nyckel]))
        if "filename" not in f:
            raise Nej("filpost utan namn i ändringen")
    if traffar:
        raise Nej("ändringen rör det som styr DB-proven: %s" % ", ".join(sorted(set(traffar))[:5]))


def _en(repo, sha, trad, namn, a, get):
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
    _forandring(repo, sha, head, get)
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
