#!/usr/bin/env python3
"""Reservationsfilen docs/zeus/RESERVATIONER.json: vem skriver var, och vilka migrationsnummer som är tagna.

Planen ända till ända 2026-11-17 (K1). Migrationsnummer har krockat tre gånger (286, 311 som blev 324, 332/333)
när de bara reserverades frivilligt i #143. Den här modulen prövar filen; tests/test_reservationer.py kör den i CI
(kontrakt.yml, "Alla Python-tester"), så ingen workflow ändras.

    python3 scripts/reservationer.py           # skriver ut nästa lediga migrationsnummer
    python3 scripts/reservationer.py --prova   # prövar filen mot supabase/migrations/, utfall 0 eller 1

Allt utom git-läsningen är rena funktioner, så att testerna kan pröva dem med syntetiska data.
Bara standardbiblioteket.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
FIL = REPO / "docs" / "zeus" / "RESERVATIONER.json"
MIGRATIONER = REPO / "supabase" / "migrations"

# Från och med detta nummer gäller reservationsfilen. Äldre nummer reserverades i #143.
FORSTA = 332
STATUSAR = ("reserverad", "oppen", "mergad", "i_drift", "struken")
MIGRATIONSFIL = re.compile(r"^(\d{3,})_[A-Za-z0-9_]+\.sql$")
# Grenar där en tillagd migration måste ha en reservation med just den grenen. Övriga grenar (driftflödets
# zeus-drift-godkand/kvitto-*, äldre kvittogrenar utan prefix) prövas bara mot att numret är reserverat alls.
AGENTPREFIX = ("claude/", "codex/")
BOTPREFIX = "zeus-drift-godkand/"


def ladda(sokvag: Path = FIL) -> dict:
    return json.loads(sokvag.read_text(encoding="utf-8"))


def migrationsnummer(filnamn: str) -> int | None:
    """Numret i en migrationsfils namn (NNN_namn.sql), annars None. Bara filnamnet, ingen mapp."""
    m = MIGRATIONSFIL.match(filnamn)
    return int(m.group(1)) if m else None


def nummer_pa_disk(mapp: Path = MIGRATIONER) -> list[int]:
    """Migrationsnummer direkt i supabase/migrations/ (strukna/ räknas inte)."""
    ut = []
    for p in mapp.iterdir():
        n = migrationsnummer(p.name) if p.is_file() else None
        if n is not None:
            ut.append(n)
    return sorted(ut)


# --- Formen -------------------------------------------------------------------------------------------------------

def fel_i_form(data) -> list[str]:
    """Alla formfel på en gång (tom lista = godkänd)."""
    fel: list[str] = []
    if not isinstance(data, dict):
        return ["filen är inte ett JSON-objekt"]
    for nyckel in ("version", "samordnare", "agare", "regler", "migrationer", "omraden", "uppdrag"):
        if nyckel not in data:
            fel.append(f"fältet {nyckel} saknas")
    if fel:
        return fel
    if not isinstance(data["version"], int) or isinstance(data["version"], bool) or data["version"] < 1:
        fel.append("version ska vara ett heltal >= 1")
    agare = data["agare"]
    if not (isinstance(agare, list) and agare and all(isinstance(a, str) and a for a in agare)
            and len(set(agare)) == len(agare)):
        fel.append("agare ska vara en lista med unika namn")
        agare = []
    if "delade" in agare:
        fel.append("delade kan inte vara en ägare")
    if data["samordnare"] not in agare:
        fel.append(f"samordnaren {data['samordnare']!r} finns inte bland ägarna")
    regler = data["regler"]
    if not (isinstance(regler, str) and regler.strip()
            or isinstance(regler, list) and regler and all(isinstance(r, str) and r.strip() for r in regler)):
        fel.append("regler ska vara en text eller en lista med texter")

    if not isinstance(data["migrationer"], list):
        fel.append("migrationer ska vara en lista")
    else:
        sedda: dict[int, int] = {}
        for i, rad in enumerate(data["migrationer"]):
            var = f"migrationer[{i}]"
            if not isinstance(rad, dict):
                fel.append(f"{var} är inte ett objekt")
                continue
            for falt in ("nummer", "agare", "gren", "pr", "syfte", "status"):
                if falt not in rad:
                    fel.append(f"{var}: fältet {falt} saknas")
            n = rad.get("nummer")
            if not isinstance(n, int) or isinstance(n, bool):
                fel.append(f"{var}: nummer ska vara ett heltal")
            else:
                var = f"migration {n}"
                if n < FORSTA:
                    fel.append(f"{var}: reservationsfilen gäller från {FORSTA}")
                if n in sedda:
                    fel.append(f"{var}: numret är reserverat två gånger")
                sedda[n] = i
            if "agare" in rad and rad["agare"] not in agare:
                fel.append(f"{var}: okänd ägare {rad['agare']!r}")
            if "gren" in rad and not (isinstance(rad["gren"], str) and rad["gren"].strip()):
                fel.append(f"{var}: gren saknas")
            pr = rad.get("pr")
            if pr is not None and (not isinstance(pr, int) or isinstance(pr, bool) or pr < 1):
                fel.append(f"{var}: pr ska vara ett PR-nummer eller null")
            if "syfte" in rad and not (isinstance(rad["syfte"], str) and rad["syfte"].strip()):
                fel.append(f"{var}: syfte saknas")
            if "status" in rad and rad["status"] not in STATUSAR:
                fel.append(f"{var}: okänd status {rad['status']!r} (tillåtna: {', '.join(STATUSAR)})")

    omraden = data["omraden"]
    if not isinstance(omraden, dict):
        fel.append("omraden ska vara ett objekt")
    else:
        for namn, monster in omraden.items():
            if namn != "delade" and namn not in agare:
                fel.append(f"omraden: okänd ägare {namn!r}")
            if not (isinstance(monster, list) and all(isinstance(m, str) and m.strip() for m in monster)):
                fel.append(f"omraden.{namn} ska vara en lista med sökvägsmönster")
                continue
            for m in monster:
                if m.startswith("/") or "\\" in m or ".." in m.split("/"):
                    fel.append(f"omraden.{namn}: {m!r} ska vara en relativ sökväg med /")

    if not isinstance(data["uppdrag"], list):
        fel.append("uppdrag ska vara en lista")
    else:
        ider = set()
        for i, u in enumerate(data["uppdrag"]):
            if not isinstance(u, dict):
                fel.append(f"uppdrag[{i}] är inte ett objekt")
                continue
            for falt in ("id", "vad", "byggare", "granskare", "lage", "gren", "pr"):
                if falt not in u:
                    fel.append(f"uppdrag[{i}]: fältet {falt} saknas")
            if u.get("id") in ider:
                fel.append(f"uppdrag[{i}]: id {u.get('id')!r} finns två gånger")
            ider.add(u.get("id"))
            if "byggare" in u and u["byggare"] not in agare:
                fel.append(f"uppdrag[{i}]: okänd byggare {u['byggare']!r}")
            if u.get("byggare") is not None and u.get("byggare") == u.get("granskare"):
                fel.append(f"uppdrag[{i}]: byggaren granskar aldrig sitt eget")
            pr = u.get("pr")
            if pr is not None and (not isinstance(pr, int) or isinstance(pr, bool) or pr < 1):
                fel.append(f"uppdrag[{i}]: pr ska vara ett PR-nummer eller null")
    return fel


# --- Migrationsfilerna --------------------------------------------------------------------------------------------

def fel_mot_filer(data: dict, pa_disk) -> list[str]:
    """Varje migrationsfil från FORSTA har en rad, och ingen fil finns för ett struket nummer."""
    rader = {r.get("nummer"): r for r in data.get("migrationer", []) if isinstance(r, dict)}
    fel = []
    for n in sorted(set(pa_disk)):
        if n < FORSTA:
            continue
        if n not in rader:
            fel.append(f"migration {n} finns i supabase/migrations/ men är inte reserverad i RESERVATIONER.json")
        elif rader[n].get("status") == "struken":
            fel.append(f"migration {n} finns i supabase/migrations/ men numret är struket")
    return fel


def fel_i_pr(data: dict, gren: str, tillagda) -> list[str]:
    """En PR:s tillagda migrationer (nummer) prövas mot grenen. Agentgrenar (claude/, codex/) måste ha en reservation
    med just sin gren; driftflödets och andra grenar prövas bara mot att numret är reserverat."""
    rader = {r.get("nummer"): r for r in data.get("migrationer", []) if isinstance(r, dict)}
    agentgren = gren.startswith(AGENTPREFIX) and not gren.startswith(BOTPREFIX)
    fel = []
    for n in sorted(set(tillagda)):
        if n < FORSTA:
            continue
        rad = rader.get(n)
        if rad is None:
            fel.append(f"PR:en lägger till migration {n}, som inte är reserverad")
        elif agentgren and rad.get("gren") != gren:
            fel.append(f"PR:en från {gren} lägger till migration {n}, som är reserverad för {rad.get('gren')}"
                       f" ({rad.get('agare')})")
    return fel


def tillagda_migrationer(rot: Path = REPO, rev: str = "HEAD^1..HEAD") -> list[int] | None:
    """Migrationsnummer som läggs till i rev-intervallet (samma HEAD^1..HEAD som wall_check i kontrakt.yml: på en PR
    är HEAD mergecommiten och HEAD^1 basen). None när git inte kan läsa intervallet (grund klon, ingen förälder,
    ingen git): då hoppar anroparen över provet i stället för att fälla."""
    fran, _, till = rev.partition("..")
    try:
        ut = subprocess.run(["git", "-C", str(rot), "diff", "--name-only", "--no-renames", "--diff-filter=A",
                             fran, till, "--", "supabase/migrations/"],
                            capture_output=True, text=True, encoding="utf-8", timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if ut.returncode != 0:
        return None
    nummer = []
    for rad in ut.stdout.splitlines():
        delar = rad.strip().split("/")
        if len(delar) == 3 and delar[:2] == ["supabase", "migrations"]:
            n = migrationsnummer(delar[2])
            if n is not None:
                nummer.append(n)
    return sorted(nummer)


# --- Skrivområden -------------------------------------------------------------------------------------------------

def _tecken(monster: str) -> list[str]:
    """Ett mönster som tecken: '**' (vad som helst, även /), '*' (vad som helst utom /) och bokstavliga tecken."""
    ut, i = [], 0
    while i < len(monster):
        if monster.startswith("**", i):
            ut.append("**")
            i += 2
            while monster.startswith("*", i):
                i += 1
        elif monster[i] == "*":
            ut.append("*")
            i += 1
        else:
            ut.append(monster[i])
            i += 1
    return ut


def monster_overlappar(a: str, b: str) -> bool:
    """Finns det en sökväg som båda mönstren matchar? Avgörs exakt: sökning i produkten av mönstrens automater,
    där ett tecken som inte står bokstavligt i något av mönstren representerar alla andra tecken."""
    ta, tb = _tecken(a), _tecken(b)
    alfabet = {t for t in ta + tb if t not in ("*", "**")} | {"/", "\x00"}

    def stjarnhopp(tok, i):
        """Positioner som nås utan att läsa något (en stjärna kan matcha tomt)."""
        ut = {i}
        while i < len(tok) and tok[i] in ("*", "**"):
            i += 1
            ut.add(i)
        return ut

    def steg(tok, i, c):
        if i >= len(tok):
            return set()
        t = tok[i]
        if t == "**":
            return {i}
        if t == "*":
            return {i} if c != "/" else set()
        return {i + 1} if t == c else set()

    start = {(i, j) for i in stjarnhopp(ta, 0) for j in stjarnhopp(tb, 0)}
    sett, ko = set(start), list(start)
    while ko:
        i, j = ko.pop()
        if i == len(ta) and j == len(tb):
            return True
        for c in alfabet:
            for ni in steg(ta, i, c):
                for nj in steg(tb, j, c):
                    for p in stjarnhopp(ta, ni):
                        for q in stjarnhopp(tb, nj):
                            if (p, q) not in sett:
                                sett.add((p, q))
                                ko.append((p, q))
    return False


def fel_i_omraden(data: dict) -> list[str]:
    """Mönster under olika ägare får inte överlappa. En fil som båda måste röra står under delade, inte hos en ägare."""
    omraden = data.get("omraden", {})
    agare = [a for a in omraden if a != "delade"]
    fel = []
    for x in range(len(agare)):
        for y in range(x + 1, len(agare)):
            for ma in omraden[agare[x]]:
                for mb in omraden[agare[y]]:
                    if monster_overlappar(ma, mb):
                        fel.append(f"skrivområdena överlappar: {agare[x]} {ma!r} och {agare[y]} {mb!r}"
                                   " (lägg filen under delade)")
    return fel


# --- Nästa nummer ---------------------------------------------------------------------------------------------

def nasta_nummer(data: dict, pa_disk) -> int:
    """Nästa lediga nummer: högre än varje reservation (även strukna, ett nummer används aldrig igen) och varje fil."""
    tagna = [r["nummer"] for r in data.get("migrationer", []) if isinstance(r, dict) and isinstance(r.get("nummer"), int)]
    return max([FORSTA - 1, *tagna, *pa_disk]) + 1


def main(argv: list[str]) -> int:
    data = ladda()
    disk = nummer_pa_disk()
    if "--prova" in argv:
        fel = fel_i_form(data)
        if not fel:
            fel = fel_mot_filer(data, disk) + fel_i_omraden(data)
        for f in fel:
            print("FEL:", f)
        print("RESERVATIONER.json:", "godkänd" if not fel else f"{len(fel)} fel")
        return 1 if fel else 0
    print(nasta_nummer(data, disk))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
