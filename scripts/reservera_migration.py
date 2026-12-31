"""Lås ett nytt nummer före SQL. Ändra aldrig ett befintligt lås."""
import argparse
import json
from pathlib import Path
import re
import subprocess


ROT = Path(__file__).resolve().parents[1]
REPO = "Carneteg/Project-Zeus"
URL = f"https://github.com/{REPO}.git"
RADER = "docs/zeus/reservationer/migrationer"
REGISTER = "docs/zeus/RESERVATIONER.json"
LAS = "refs/heads/reservationer/migrationer"
FORSTA = 533


def git(rot, *args):
    p = subprocess.run(["git", "-C", str(rot), "-c", "core.quotePath=false", *args], capture_output=True,
                       text=True, timeout=60, check=True)
    return p.stdout.strip()


def referenser(rot, *namn):
    rader = git(rot, "ls-remote", "--refs", URL, *namn)
    return {ref: sha for sha, ref in (rad.split() for rad in rader.splitlines())}


def identitet(rad, n):
    if not isinstance(rad, dict):
        raise ValueError(f"{n}: ogiltig reservationsrad")
    gren = rad.get("gren")
    agare = rad.get("agare")
    if (rad.get("nummer") != n or agare not in ("codex", "claude", "cursor", "kimi")
            or not isinstance(gren, str) or not gren.startswith(agare + "/")
            or not isinstance(rad.get("syfte"), str) or not rad["syfte"].strip()):
        raise ValueError(f"{n}: ogiltig reservationsrad")
    return agare, gren


def upptagna(rot, rev):
    filer = git(rot, "ls-tree", "-r", "--name-only", rev, "--", RADER, "supabase/migrations")
    huvud = json.loads(git(rot, "show", f"{rev}:{REGISTER}"))
    nummer = {r["nummer"] for r in huvud["migrationer"]}
    for fil in filer.splitlines():
        match = re.match(r"(\d+)(?:_|\.json$)", Path(fil).name)
        if match:
            nummer.add(int(match[1]))
    return nummer


def nasta(rot):
    refs = referenser(rot, "refs/heads/main", LAS + "/*")
    tagna = upptagna(rot, refs["refs/heads/main"])
    tagna.update(int(r.split("/")[-1]) for r in refs if r.startswith(LAS + "/")
                 and r.split("/")[-1].isdigit())
    n = max(tagna | {FORSTA - 1}) + 1
    if n > 999:
        raise ValueError("Inga fler tresiffriga nummer")
    return n


def reservera(rot, n):
    if not FORSTA <= n <= 999:
        raise ValueError(f"Välj nummer {FORSTA}–999")
    gren = git(rot, "symbolic-ref", "--short", "HEAD")
    sha = git(rot, "rev-parse", "HEAD")
    rad = json.loads(git(rot, "show", f"{sha}:{RADER}/{n}.json"))
    if identitet(rad, n)[1] != gren or rad.get("status") != "reserverad":
        raise ValueError(f"{n}: reservera på den egna bygggrenen före SQL")
    ref = f"{LAS}/{n}"
    bygg = f"refs/heads/{gren}"
    refs = referenser(rot, "refs/heads/main", bygg, ref)
    if refs.get(bygg) != sha:
        raise ValueError("Pusha först reservationscommiten på den egna grenen")
    if ref in refs:
        if refs[ref] == sha:
            return sha
        raise ValueError(f"{n}: redan låst vid {refs[ref]}")
    bas = refs["refs/heads/main"]
    try:
        git(rot, "merge-base", "--is-ancestor", bas, sha)
    except subprocess.CalledProcessError as fel:
        if fel.returncode != 1:
            raise
        raise ValueError("Bygggrenen är inte uppdaterad med main. Ta in main före bokning.") from fel
    if n in upptagna(rot, bas):
        raise ValueError(f"{n}: upptaget på main")
    filer = git(rot, "ls-tree", "-r", "--name-only", sha, "--", "supabase/migrations", "supabase/rollback")
    if any(Path(f).name.startswith(f"{n}_") for f in filer.splitlines()):
        raise ValueError("Reservera före SQL")
    # Tomt förväntat värde: servern får bara skapa, aldrig flytta ens
    # framåt. Läs tillbaka även om svaret på pushen uteblir. Inget omtag.
    try:
        git(rot, "push", "--no-follow-tags", f"--force-with-lease={ref}:", URL, f"{sha}:{ref}")
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
        pass
    if referenser(rot, ref).get(ref) != sha:
        raise ValueError(f"{n}: upptaget eller låset kunde inte bekräftas. Stopp före SQL.")
    return sha


def las_rad(rot, sha, n):
    if not re.fullmatch("[0-9a-f]{40}", sha):
        raise ValueError("Ogiltig låsversion")
    # Läs bara den version som ls-remote angav, utan att flytta lokala grenar.
    git(rot, "fetch", "--no-tags", "--no-write-fetch-head", "--depth=1", URL, f"{LAS}/{n}")
    return json.loads(git(rot, "show", f"{sha}:{RADER}/{n}.json"))


def kontrollera_pr(rot, gren):
    """PR-jobbets HEAD är GitHubs provmerge, första föräldern är basen."""
    diff = git(rot, "diff", "--no-renames", "--diff-filter=A", "--name-only",
               "HEAD^1", "HEAD", "--", RADER, "supabase/migrations")
    nummer = set()
    if git(rot, "diff", "--name-only", "HEAD^1", "HEAD", "--", REGISTER):
        def gamla_rader(rev):
            data = json.loads(git(rot, "show", f"{rev}:{REGISTER}"))
            return {r["nummer"] for r in data["migrationer"] if r["nummer"] >= FORSTA}
        if gamla_rader("HEAD") - gamla_rader("HEAD^1"):
            raise ValueError("Nya nummer kräver egen radfil och nummerlås")
    for fil in diff.splitlines():
        match = re.fullmatch(rf"(?:{RADER}/|supabase/migrations/)([0-9]{{3}})(?:\.json|_.*\.sql)",
                             fil, re.IGNORECASE)
        if match and int(match[1]) >= FORSTA:
            nummer.add(int(match[1]))
    if not nummer:
        return
    refs = referenser(rot, *(f"{LAS}/{n}" for n in sorted(nummer)))
    for n in sorted(nummer):
        sha = refs.get(f"{LAS}/{n}")
        if not sha:
            raise ValueError(f"{n}: gemensamt nummerlås saknas")
        ursprung = las_rad(rot, sha, n)
        rad = json.loads(git(rot, "show", f"HEAD:{RADER}/{n}.json"))
        if (identitet(rad, n) != identitet(ursprung, n)
                or ursprung.get("status") != "reserverad" or rad.get("gren") != gren):
            raise ValueError(f"{n}: låset tillhör inte denna reservation och gren")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("nummer", type=int, nargs="?", help="Utelämna för ett obokat förslag")
    args = parser.parse_args()
    try:
        if args.nummer is None:
            print(f"Förslag (inte bokat): {nasta(ROT)}")
        else:
            print(f"{args.nummer} låst vid {reservera(ROT, args.nummer)}")
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as fel:
        parser.exit(1, f"Stopp före SQL. Kontrollera main, egen gren och lås: {fel}\n")
