#!/usr/bin/env python3
"""Reservationsfilen docs/zeus/RESERVATIONER.json: vem skriver var, och vilka migrationsnummer som är tagna.

Planen ända till ända 2026-11-17 (K1). Migrationsnummer har krockat tre gånger (286, 311 som blev 324, 332/333)
när de bara reserverades frivilligt i #143. Den här modulen prövar filen; tests/test_reservationer.py kör den i CI
(kontrakt.yml, "Alla Python-tester"), så ingen workflow ändras.

    python3 scripts/reservationer.py           # skriver ut nästa lediga migrationsnummer
    python3 scripts/reservationer.py --prova   # prövar filen mot supabase/migrations/, utfall 0 eller 1

Raderna finns i två källor: huvudfilen (befintliga rader) och docs/zeus/reservationer/, en fil per ny rad
(uppdrag/<id>.json, migrationer/<nummer>.json). ladda() och reservationer_i_rev() ger den sammanslagna vyn.

Allt utom git-läsningen är rena funktioner, så att testerna kan pröva dem med syntetiska data.
Bara standardbiblioteket.
"""
from __future__ import annotations

import importlib.util
import json
import os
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
# En rad med denna status i basen stryks aldrig, och dess fil tas aldrig bort (databasen behåller migrationen).
LAST_STATUS = ("mergad", "i_drift")
# Tillåtna statusbyten, prövade mot basens rad. Oförändrad status är alltid tillåten. reserverad och oppen byts fritt;
# därifrån framåt till mergad eller i_drift (av vilken part som helst) eller till struken (bara av ägaren, se
# fel_i_andrade_rader); mergad bara till i_drift; i_drift och struken är slutlägen.
STATUSBYTEN = {
    "reserverad": {"oppen", "mergad", "i_drift", "struken"},
    "oppen": {"reserverad", "mergad", "i_drift", "struken"},
    "mergad": {"i_drift"},
    "i_drift": set(),
    "struken": set(),
}
# Upptäckten är lika bred som Supabase CLI (<nummer>_*.sql): bindestreck, å/ä/ö och .SQL räknas också, så att en
# felnamngiven fil inte smiter förbi krockkontrollen. Vilka namn driftflödet godtar prövas separat (fel_i_filnamn).
MIGRATIONSFIL = re.compile(r"^(\d+)_.*\.sql$", re.IGNORECASE)


def _driftflodets_filnamn() -> re.Pattern:
    """FILNAMN ur scripts/zeus_drift_godkand.py, laddat från filen (modulen har bara konstanter och funktioner på
    toppnivå, så laddningen har inga sidoeffekter). Återanvänds i stället för att kopieras, så att mönstren inte
    glider isär."""
    spec = importlib.util.spec_from_file_location("_zeus_drift_godkand_for_reservationer",
                                                  Path(__file__).resolve().parent / "zeus_drift_godkand.py")
    modul = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(modul)
    return modul.FILNAMN


DRIFTNAMN = _driftflodets_filnamn()
# Agentgrenarna och vilken part de hör till (för regeln om andras rader).
AGENTPREFIX = {"claude/": "claude", "codex/": "codex", "cursor/": "cursor", "kimi/": "kimi"}
# Parter som bara bygger på uppdrag från samordnaren: deras grenar kräver en uppdragsrad med just grenen och byggaren.
UPPDRAGSPARTER = ("cursor", "kimi")
# Driftflödets grenar lägger aldrig till migrationer. Lägger de ändå till en prövas bara att numret är reserverat;
# ändrar eller tar de bort en migration från FORSTA nekas det. Alla andra grenar (agentgrenar, zeus/, äldre
# kvittogrenar, övriga) måste ha en reservation med just sin gren för det de lägger till.
BOTPREFIX = "zeus-drift-godkand/"
RELFIL = "docs/zeus/RESERVATIONER.json"

# En rad per fil (Tobias 2026-11-29: "ja, bygg delningen av RESERVATIONER.json"). Varje PR lade till en rad sist i
# huvudfilens listor, så varje merge gav konflikt i alla öppna PR:er och CI-kedjan kördes om. Nya rader skrivs nu
# som egen fil: reservationer/uppdrag/<id>.json och reservationer/migrationer/<nummer>.json, med radobjektet som
# innehåll. Befintliga rader står kvar i huvudfilen. ladda() ger den sammanslagna vyn, som alla prov arbetar på.
KATALOG = FIL.parent / "reservationer"
RELKATALOG = "docs/zeus/reservationer"
# Lista i huvudfilen -> underkatalog och nyckeln som filnamnet är.
KALLOR = {"uppdrag": "id", "migrationer": "nummer"}
# Tillåtna filnamn i katalogen: samma mönster som RADFIL i scripts/kodhandelser.py, så att ingen läsare tyst hoppar
# över en fil som provet godtar (inga mellanslag, inga å/ä/ö).
RADFILNAMN = re.compile(r"^[A-Za-z0-9._-]{1,200}\.json$")


def _radnyckel(lista: str, rad) -> str | None:
    """Filnamnet (utan .json) som raden ska ha, eller None när nyckeln saknas eller har fel typ."""
    if not isinstance(rad, dict):
        return None
    v = rad.get(KALLOR[lista])
    if lista == "migrationer":
        return str(v) if isinstance(v, int) and not isinstance(v, bool) else None
    return v if isinstance(v, str) and v else None


def _las_radfiler(filer) -> tuple[dict, list[str]]:
    """Radfilerna som {lista: [(filnamn, rad)]} och felen. filer: [(relativ sökväg under katalogen, text)]; text är
    None när filen inte gick att läsa. Filnamnet ska vara exakt radens id respektive nummer."""
    rader: dict[str, list] = {k: [] for k in KALLOR}
    fel = []
    for rel, text in sorted(filer):
        delar = rel.split("/")
        if len(delar) != 2 or delar[0] not in KALLOR or not delar[1].endswith(".json"):
            fel.append(f"{RELKATALOG}/{rel}: bara uppdrag/<id>.json och migrationer/<nummer>.json hör hemma här")
            continue
        lista, namn = delar[0], delar[1][:-len(".json")]
        if not RADFILNAMN.match(delar[1]):
            fel.append(f"{RELKATALOG}/{rel}: filnamnet får bara ha A–Z, a–z, 0–9, punkt, understreck och bindestreck"
                       f" ({RADFILNAMN.pattern})")
            continue
        try:
            rad = json.loads(text) if text is not None else None
        except ValueError:
            rad = None
        if not isinstance(rad, dict):
            fel.append(f"{RELKATALOG}/{rel}: filen är inte ett JSON-objekt")
            continue
        nyckel = _radnyckel(lista, rad)
        if nyckel != namn:
            fel.append(f"{RELKATALOG}/{rel}: filnamnet ska vara radens {KALLOR[lista]} ({nyckel!r}.json)")
        rader[lista].append((namn, rad))
    return rader, fel


def sla_ihop(huvud, radfiler: dict) -> tuple[dict, list[str]]:
    """Huvudfilen plus katalogens rader: (sammanslagen vy, fel). Huvudfilens rader kommer först i sin ordning,
    därefter katalogens (migrationer i nummerordning, uppdrag i namnordning). Samma id eller nummer i båda källorna
    är ett fel; huvudfilen ändras inte."""
    if not isinstance(huvud, dict):
        return huvud, []
    data = dict(huvud)
    fel = []
    for lista, nyckel in KALLOR.items():
        egna = radfiler.get(lista) or []
        if not egna:
            continue
        bas = data.get(lista)
        if not isinstance(bas, list):
            fel.append(f"{lista} i huvudfilen är inte en lista; katalogens rader slås inte ihop")
            continue
        i_huvudfilen = {_radnyckel(lista, r) for r in bas} - {None}
        if lista == "migrationer":
            egna = sorted(egna, key=lambda x: (int(x[0]) if x[0].isdigit() else 0, x[0]))
        for namn, rad in egna:
            k = _radnyckel(lista, rad)
            if k is not None and k in i_huvudfilen:
                fel.append(f"{lista}: {nyckel} {k} finns både i {RELFIL} och i {RELKATALOG}/{lista}/{namn}.json")
        data[lista] = list(bas) + [rad for _, rad in egna]
    return data, fel


def _filer_i_katalog(katalog: Path) -> tuple[list[tuple[str, str | None]], list[str]]:
    """(filer, fel) i katalogen på disk. En symbolisk länk, till en fil eller en katalog, följs aldrig och är ett
    källfel: git lagrar den som en länk (mode 120000), så innehållet i arbetskopian är inte det som checkas in."""
    if katalog.is_symlink():
        return [], [f"{RELKATALOG}: katalogen är en symbolisk länk; radfilerna ska ligga i repot som vanliga filer"]
    if not katalog.is_dir():
        return [], []
    ut, fel = [], []
    for mapp, kataloger, filer in os.walk(katalog, followlinks=False):
        for namn in sorted(kataloger + filer):
            p = Path(mapp) / namn
            rel = p.relative_to(katalog).as_posix()
            if p.is_symlink():
                fel.append(f"{RELKATALOG}/{rel}: en symbolisk länk är ingen radfil; skriv raden som en vanlig fil")
            elif namn in filer:
                try:
                    text = p.read_text(encoding="utf-8")
                except (OSError, ValueError):
                    text = None
                ut.append((rel, text))
    return sorted(ut), sorted(fel)


def ladda_med_fel(sokvag: Path = FIL, katalog: Path | None = None) -> tuple[dict, list[str]]:
    """(sammanslagen vy, källfel): huvudfilen plus en fil per rad i katalogen (standard: reservationer/ bredvid
    huvudfilen). Källfelen är symboliska länkar, ogiltiga filnamn, filnamn som inte är radens id/nummer, filer som
    inte är JSON-objekt, okända filer och samma id eller nummer i båda källorna."""
    huvud = json.loads(sokvag.read_text(encoding="utf-8"))
    filer, lankfel = _filer_i_katalog(sokvag.parent / "reservationer" if katalog is None else katalog)
    rader, fel = _las_radfiler(filer)
    data, fel2 = sla_ihop(huvud, rader)
    return data, lankfel + fel + fel2


def ladda(sokvag: Path = FIL, katalog: Path | None = None) -> dict:
    """Den sammanslagna vyn (huvudfil + katalog). Källfelen ger ladda_med_fel och --prova."""
    return ladda_med_fel(sokvag, katalog)[0]


def nya_rader_i_huvudfilen(fore, efter) -> list[str]:
    """Varningar (inte fel) för rader som PR:en lägger till i huvudfilens listor i stället för som egen fil. fore och
    efter är huvudfilen ensam (inte den sammanslagna vyn), i basen respektive PR:en. Öppna PR:er från tiden före
    delningen ska inte fällas, så det här är bara en utskrift."""
    if not isinstance(efter, dict):
        return []
    ut = []
    for lista, nyckel in KALLOR.items():
        fore_lista = fore.get(lista) if isinstance(fore, dict) else None
        fore_n = {_radnyckel(lista, r) for r in fore_lista} if isinstance(fore_lista, list) else set()
        efter_lista = efter.get(lista)
        for rad in efter_lista if isinstance(efter_lista, list) else []:
            k = _radnyckel(lista, rad)
            if k is not None and k not in fore_n:
                ut.append(f"VARNING: {lista} {nyckel} {k} läggs till i {RELFIL}; nya rader skrivs som egen fil,"
                          f" {RELKATALOG}/{lista}/{k}.json, så att PR:er inte krockar i huvudfilen")
    return ut


def migrationsnummer(filnamn: str) -> int | None:
    """Numret i en migrationsfils namn (NNN_namn.sql), annars None. Bara filnamnet, ingen mapp."""
    m = MIGRATIONSFIL.match(filnamn)
    return int(m.group(1)) if m else None


def migrationsfiler_pa_disk(mapp: Path = MIGRATIONER) -> list[str]:
    """Namnen på migrationsfilerna direkt i supabase/migrations/ (strukna/ räknas inte)."""
    return sorted(p.name for p in mapp.iterdir() if p.is_file() and migrationsnummer(p.name) is not None)


def nummer_pa_disk(mapp: Path = MIGRATIONER) -> list[int]:
    """Migrationsnummer direkt i supabase/migrations/, ett per fil (dubbletter står kvar)."""
    return sorted(migrationsnummer(n) for n in migrationsfiler_pa_disk(mapp))


def fel_i_filnamn(namn) -> list[str]:
    """En migrationsfil från FORSTA måste ha ett namn som driftflödet godtar (scripts/zeus_drift_godkand.py)."""
    fel = []
    for n in sorted(namn):
        nr = migrationsnummer(n)
        if nr is not None and nr >= FORSTA and not DRIFTNAMN.match(n):
            fel.append(f"migrationsfilen {n!r} har ett namn som driftflödet inte godtar ({DRIFTNAMN.pattern})")
    return fel


def _rader(data) -> dict:
    """Raderna per nummer; bara rader vars nummer är ett heltal (inte bool), så att en trasig rad inte ger TypeError.
    Formfelet rapporteras av fel_i_form."""
    if not isinstance(data, dict) or not isinstance(data.get("migrationer"), list):
        return {}
    return {r["nummer"]: r for r in data["migrationer"]
            if isinstance(r, dict) and isinstance(r.get("nummer"), int) and not isinstance(r.get("nummer"), bool)}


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
        delade = omraden.get("delade", [])
        if isinstance(delade, list):
            for m in delade:
                if not isinstance(m, str):
                    continue
                if any(t in m for t in "*?[]"):
                    fel.append(f"omraden.delade: {m!r} ska vara en exakt filsökväg utan jokertecken")
                for namn, monster in omraden.items():
                    if namn != "delade" and isinstance(monster, list) and m in monster:
                        fel.append(f"omraden.delade: {m!r} står också ordagrant under {namn}")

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
            for falt in ("id", "vad", "byggare", "granskare", "lage", "gren"):
                if falt in u and not isinstance(u[falt], str):
                    fel.append(f"uppdrag[{i}]: {falt} ska vara en sträng")
            if isinstance(u.get("id"), str):
                if u["id"] in ider:
                    fel.append(f"uppdrag[{i}]: id {u['id']!r} finns två gånger")
                ider.add(u["id"])
            if "byggare" in u and u["byggare"] not in agare:
                fel.append(f"uppdrag[{i}]: okänd byggare {u['byggare']!r}")
            if u.get("byggare") is not None and u.get("byggare") == u.get("granskare"):
                fel.append(f"uppdrag[{i}]: byggaren granskar aldrig sitt eget")
            if "reserv" in u:
                # Kanon 2026-11-23: reserven tar över efter 4 timmar utan push. Valfritt fält.
                if u["reserv"] is not None and (not isinstance(u["reserv"], str) or u["reserv"] not in agare):
                    fel.append(f"uppdrag[{i}]: okänd reserv {u['reserv']!r}")
                elif u["reserv"] is not None and u["reserv"] == u.get("byggare"):
                    fel.append(f"uppdrag[{i}]: reserven kan inte vara byggaren")
            pr = u.get("pr")
            if pr is not None and (not isinstance(pr, int) or isinstance(pr, bool) or pr < 1):
                fel.append(f"uppdrag[{i}]: pr ska vara ett PR-nummer eller null")
    return fel


# --- Migrationsfilerna --------------------------------------------------------------------------------------------

def fel_mot_filer(data: dict, pa_disk) -> list[str]:
    """Varje migrationsfil från FORSTA har en rad, inget nummer finns två gånger på disk, ingen fil finns för ett
    struket nummer, och en rad som står som mergad eller i_drift har sin fil. pa_disk är en lista med ett nummer per
    fil (dubbletter står kvar)."""
    rader = _rader(data)
    fel = []
    antal: dict[int, int] = {}
    for n in pa_disk:
        antal[n] = antal.get(n, 0) + 1
    for n in sorted(antal):
        if n < FORSTA:
            continue
        if antal[n] > 1:
            fel.append(f"migration {n} finns {antal[n]} gånger i supabase/migrations/ (ett nummer, en fil)")
        if n not in rader:
            fel.append(f"migration {n} finns i supabase/migrations/ men är inte reserverad i RESERVATIONER.json")
        elif rader[n].get("status") == "struken":
            fel.append(f"migration {n} finns i supabase/migrations/ men numret är struket")
    for n, rad in rader.items():
        if rad.get("status") in ("mergad", "i_drift") and n not in antal:
            fel.append(f"migration {n} står som {rad.get('status')} men saknas i supabase/migrations/")
    return fel


def _som_andringar(andringar) -> dict:
    """En lista tolkas som tillagda nummer; annars {"A": [...], "M": [...], "D": [...]}."""
    if isinstance(andringar, dict):
        return {k: list(andringar.get(k, [])) for k in ("A", "M", "D")}
    return {"A": list(andringar), "M": [], "D": []}


def part_for_gren(gren: str) -> str | None:
    for prefix, part in AGENTPREFIX.items():
        if gren.startswith(prefix):
            return part
    return None


def fel_i_pr(data: dict, gren: str, andringar, fore: dict | None = None, extern: str | None = None) -> list[str]:
    """En PR:s migrationsändringar från FORSTA prövas mot grenen och reservationsfilen.

    - Tillagd (A): numret ska vara reserverat. Varje gren utom driftflödets ska ha en rad med just sin gren, och en
      gren med part (claude/, codex/, cursor/, kimi/) en rad där agare är den parten.
    - Ändrad (M): bara radens ägare, sett till part, får ändra en befintlig migration, så att ägaren kan rätta från en
      uppföljningsgren. Grenar utan part, driftflödets inräknat, får inte ändra en befintlig migration.
    - Borttagen (D): prövas som en ändring (grenens part ska vara agare i basens rad), raden ska stå som struken i
      PR:ens version, och en rad som i basen är mergad eller i_drift får aldrig få sin fil borttagen. git diff körs
      med --no-renames, så ett namnbyte är borttagen plus tillagd; samma nummer både borttaget och tillagt räknas som
      en ändring av numret.
    fore är reservationsfilen i basen (radens ägare läses där i första hand). extern är satt (med orsak) när PR:en
    inte får räknas som en part trots prefixet: en fork, eller en händelse som inte gick att läsa i CI. Då nekas
    varje tillagd, ändrad eller borttagen migration från FORSTA."""
    a = _som_andringar(andringar)
    rader, fore_rader = _rader(data), _rader(fore)
    tillagda, borttagna = set(a["A"]), set(a["D"])
    andrade = set(a["M"]) | (tillagda & borttagna)
    tillagda -= andrade
    borttagna -= andrade
    part = None if extern else part_for_gren(gren)
    if extern:
        gren = f"{gren} [ingen part: {extern}]"
    kravgren = not gren.startswith(BOTPREFIX)
    fel = []
    for n in sorted(tillagda):
        if n < FORSTA:
            continue
        if extern:
            fel.append(f"PR:en från {gren} lägger till migration {n}; en PR utan part lägger inte till migrationer")
            continue
        rad = rader.get(n)
        if rad is None:
            fel.append(f"PR:en lägger till migration {n}, som inte är reserverad")
            continue
        if kravgren and rad.get("gren") != gren:
            fel.append(f"PR:en från {gren} lägger till migration {n}, som är reserverad för {rad.get('gren')}"
                       f" ({rad.get('agare')})")
        if part is not None and rad.get("agare") != part:
            fel.append(f"PR:en från {gren} ({part}) lägger till migration {n}, men raden har agare"
                       f" {rad.get('agare')!r}")
    for n in sorted(andrade):
        if n < FORSTA:
            continue
        rad = fore_rader.get(n) or rader.get(n)
        if rad is None:
            fel.append(f"PR:en ändrar migration {n}, som inte är reserverad")
        elif part is None:
            fel.append(f"PR:en från {gren} ändrar den befintliga migrationen {n}; bara ägarens grenar"
                       f" ({rad.get('agare')}/) får det")
        elif rad.get("agare") != part:
            fel.append(f"PR:en från {gren} ({part}) ändrar migration {n}, som {rad.get('agare')} äger")
    for n in sorted(borttagna):
        if n < FORSTA:
            continue
        bas = fore_rader.get(n) or rader.get(n)
        if bas is None:
            fel.append(f"PR:en tar bort migration {n}, som inte är reserverad")
            continue
        if bas.get("status") in LAST_STATUS:
            fel.append(f"PR:en tar bort migration {n}, som står som {bas.get('status')}; en mergad migration eller"
                       " en i drift tas aldrig bort")
        if part is None or bas.get("agare") != part:
            fel.append(f"PR:en från {gren} tar bort migration {n}, som {bas.get('agare')} äger; bara ägarens part"
                       " får ta bort")
        if rader.get(n, {}).get("status") != "struken":
            fel.append(f"PR:en tar bort migration {n} utan att raden står som struken")
    return fel


def fel_i_andrade_rader(fore: dict | None, efter: dict, gren: str, extern: str | None = None) -> list[str]:
    """Ingen rad som finns i basen får tas bort, oavsett ägare: ett nummer som inte ska användas står kvar med status
    struken, så att det aldrig återanvänds. Status struken sätts bara av radens ägare (grenens part är agare i basens
    rad), och aldrig på en rad som i basen är mergad eller i_drift. agare och gren på en rad som den andra parten äger
    får inte ändras; övriga statusbyten, pr och syfte får det. En gren utan agentprefix äger inga rader. fore är
    filen i basen (None = fanns inte)."""
    if not fore:
        return []
    part = None if extern else part_for_gren(gren)
    if extern:
        gren = f"{gren} [ingen part: {extern}]"
    fore_rader, efter_rader = _rader(fore), _rader(efter)
    fel = []
    for n, gammal in sorted(fore_rader.items()):
        ny = efter_rader.get(n)
        if ny is None:
            fel.append(f"PR:en från {gren} tar bort raden för migration {n} ({gammal.get('agare')}); ett nummer som"
                       " inte ska användas står kvar med status struken")
            continue
        fran, till = gammal.get("status"), ny.get("status")
        if fran != till and fran in STATUSBYTEN and till not in STATUSBYTEN[fran]:
            fel.append(f"PR:en från {gren} byter status på migration {n} från {fran} till {till}, vilket ordningen"
                       " inte tillåter (reserverad/oppen → mergad → i_drift; struken och i_drift är slutlägen)")
        if ny.get("status") == "struken" and gammal.get("status") != "struken":
            if gammal.get("status") in LAST_STATUS:
                fel.append(f"PR:en från {gren} stryker migration {n}, som står som {gammal.get('status')}; en mergad"
                           " migration eller en i drift stryks inte")
            if part is None or gammal.get("agare") != part:
                fel.append(f"PR:en från {gren} stryker migration {n}, som {gammal.get('agare')} äger; bara ägarens"
                           " part får sätta struken")
        if gammal.get("agare") == part:
            continue
        for falt in ("agare", "gren"):
            if ny.get(falt) != gammal.get(falt):
                fel.append(f"PR:en från {gren} ändrar {falt} på migration {n}, som {gammal.get('agare')} äger"
                           f" ({gammal.get(falt)!r} till {ny.get(falt)!r})")
    return fel


def _git(rot: Path, *args) -> subprocess.CompletedProcess | None:
    try:
        return subprocess.run(["git", "-C", str(rot), *args], capture_output=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None


def andrade_migrationer(rot: Path = REPO, rev: str = "HEAD^1..HEAD") -> dict | None:
    """Migrationsnummer som läggs till (A), ändras (M) och tas bort (D) i rev-intervallet, med samma HEAD^1..HEAD som
    wall_check i kontrakt.yml: på en PR är HEAD mergecommiten och HEAD^1 basen, så en fil som PR:en själv lägger till
    syns som A även efter flera commits och efter att grenen tagit in main. --no-renames: ett namnbyte blir D plus A.
    -z: sökvägar med å, ä, ö och mellanslag kommer ociterade. None när git inte kan läsa intervallet."""
    fran, _, till = rev.partition("..")
    ut = _git(rot, "diff", "-z", "--name-status", "--no-renames", fran, till, "--", "supabase/migrations/")
    if ut is None or ut.returncode != 0:
        return None
    falt = ut.stdout.decode("utf-8", "surrogateescape").split("\0")
    res = {"A": [], "M": [], "D": []}
    for i in range(0, len(falt) - 1, 2):
        status, sokvag = falt[i][:1], falt[i + 1]
        delar = sokvag.split("/")
        if len(delar) == 3 and delar[:2] == ["supabase", "migrations"]:
            n = migrationsnummer(delar[2])
            if n is not None:
                res[status if status in ("A", "D") else "M"].append(n)
    return {k: sorted(v) for k, v in res.items()}


def tillagda_migrationer(rot: Path = REPO, rev: str = "HEAD^1..HEAD") -> list[int] | None:
    """Bara de tillagda numren ur andrade_migrationer."""
    a = andrade_migrationer(rot, rev)
    return None if a is None else a["A"]


def _radfiler_i_rev(rot: Path, rev: str) -> list[tuple[str, str | None]] | None:
    """Katalogens filer i en revision som [(relativ sökväg, text)], eller None vid git-fel. ls-tree listar dem och
    ett enda cat-file --batch läser alla, så antalet git-anrop beror inte på antalet rader. Bara vanliga filer (mode
    100644/100755) läses: en symbolisk länk (120000) och en undermodul (commit) är inga rader i basen och hoppas
    över, så att en bas som redan har en sådan inte låser PR-provet; på grenen fäller --prova dem."""
    lista = _git(rot, "ls-tree", "-r", "-z", "--full-tree", rev, "--", RELKATALOG + "/")
    if lista is None or lista.returncode != 0:
        return None
    poster = []
    for post in lista.stdout.decode("utf-8", "surrogateescape").split("\0"):
        if not post:
            continue
        meta, _, sokvag = post.partition("\t")
        delar = meta.split()
        if (len(delar) == 3 and delar[0] in ("100644", "100755") and delar[1] == "blob"
                and sokvag.startswith(RELKATALOG + "/")):
            poster.append((sokvag[len(RELKATALOG) + 1:], delar[2]))
    if not poster:
        return []
    try:
        ut = subprocess.run(["git", "-C", str(rot), "cat-file", "--batch"], capture_output=True, timeout=60,
                            input="".join(sha + "\n" for _, sha in poster).encode())
    except (OSError, subprocess.SubprocessError):
        return None
    if ut.returncode != 0:
        return None
    data, pos, filer = ut.stdout, 0, []
    for rel, _ in poster:
        slut = data.find(b"\n", pos)
        if slut < 0:
            return None
        huvud = data[pos:slut].split()
        if len(huvud) != 3 or huvud[1] != b"blob":
            return None
        storlek = int(huvud[2])
        innehall = data[slut + 1:slut + 1 + storlek]
        pos = slut + 1 + storlek + 1
        try:
            filer.append((rel, innehall.decode("utf-8")))
        except UnicodeDecodeError:
            filer.append((rel, None))
    return filer


def _huvudfil_i_rev(rot: Path, rev: str) -> tuple[bool, dict | None]:
    finns = _git(rot, "rev-parse", "--verify", "-q", rev + "^{commit}")
    if finns is None or finns.returncode != 0:
        return False, None
    lista = _git(rot, "ls-tree", "--name-only", rev, "--", RELFIL)
    if lista is None or lista.returncode != 0:
        return False, None
    if not lista.stdout.strip():
        return True, None
    ut = _git(rot, "show", f"{rev}:{RELFIL}")
    if ut is None or ut.returncode != 0:
        return False, None
    try:
        return True, json.loads(ut.stdout.decode("utf-8"))
    except ValueError:
        return False, None


def reservationer_i_rev(rot: Path = REPO, rev: str = "HEAD^1") -> tuple[bool, dict | None]:
    """(gick_att_lasa, sammanslagen vy) i en revision: huvudfilen plus katalogens radfiler, så att en borttagen
    radfil räknas som en borttagen rad. (True, None) bara när revisionen finns och inte har huvudfilen (första gången
    filen införs). Ett git-fel eller en huvudfil som inte är giltig JSON ger (False, None). En radfil i basen som
    inte är en rad (inte ett JSON-objekt, ogiltigt namn, länk, undermodul) är ingen rad i basens vy: den låser inte
    PR-provet, och en PR som tar bort den blir grön. Sådana källfel fälls av --prova på grenen som inför dem."""
    last, huvud = _huvudfil_i_rev(rot, rev)
    if not last or huvud is None:
        return last, None
    filer = _radfiler_i_rev(rot, rev)
    if filer is None:
        return False, None
    rader, _ = _las_radfiler(filer)
    return True, sla_ihop(huvud, rader)[0]


def extern_orsak(ci: bool, miljo) -> str | None:
    """Varför PR:en inte får räknas som en part, eller None. Bara i CI: grenens prefix är en samordningsuppgift, inte
    en identitet, och en gren i en fork kan heta claude/, codex/, cursor/ eller kimi/. Händelsen (GITHUB_EVENT_PATH, pull_request)
    jämförs: pull_request.head.repo.full_name mot pull_request.base.repo.full_name (eller GITHUB_REPOSITORY). Går
    händelsen inte att läsa, eller saknas fälten (head.repo är null när forken är borttagen), räknas PR:en som utan
    part: stängt läge. Reponamnen jämförs med casefold(), eftersom GitHub inte skiljer på skiftläge i dem."""
    if not ci:
        return None
    sokvag = miljo.get("GITHUB_EVENT_PATH", "")
    try:
        with open(sokvag, encoding="utf-8") as f:
            handelse = json.load(f)
        pr = handelse["pull_request"]
        huvud = pr["head"]["repo"]["full_name"]
        bas = (pr.get("base") or {}).get("repo", {}).get("full_name") or miljo.get("GITHUB_REPOSITORY")
        if not isinstance(huvud, str) or not isinstance(bas, str) or not huvud or not bas:
            raise KeyError("full_name")
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return ("händelsen i GITHUB_EVENT_PATH gick inte att läsa eller saknar pull_request.head.repo.full_name och"
                " base.repo.full_name, så grenen räknas inte som en part")
    if huvud.casefold() != bas.casefold():
        return f"PR:en kommer från en fork ({huvud}); en fork räknas aldrig som en part"
    return None


def pr_prov(rot: Path, data: dict, gren: str, ci: bool, miljo=None) -> tuple[list[str], str | None]:
    """PR-provet: (fel, orsak_att_hoppa_over). Utan gren är det inte en PR. Kan git inte läsa HEAD^1..HEAD eller
    basens reservationsfil fäller det i CI (kontrakt.yml har fetch-depth: 2) och hoppas över utanför CI. I CI avgör
    händelsen om grenen får räknas som en part (extern_orsak). miljo är os.environ om inget annat anges."""
    if not gren:
        return [], "inte en pull request (GITHUB_HEAD_REF saknas eller är tom, som på main och lokalt)"
    andringar = andrade_migrationer(rot, "HEAD^1..HEAD")
    last, fore = reservationer_i_rev(rot, "HEAD^1")
    if andringar is None or not last:
        orsak = "git kan inte läsa HEAD^1..HEAD eller basens RESERVATIONER.json (grund klon eller ingen förälder)"
        if ci:
            return [orsak + ". I CI ska checkout ha fetch-depth: 2 eller mer (kontrakt.yml); utan basen prövas inte"
                    " PR:ens migrationer och rader mot reservationsfilen"], None
        return [], orsak + "; PR-provet hoppas över utanför CI"
    extern = extern_orsak(ci, os.environ if miljo is None else miljo)
    for varning in varningar_i_pr(rot):
        print(varning)
    return (fel_i_pr(data, gren, andringar, fore, extern)
            + fel_i_andrade_rader(fore, data, gren, extern)
            + fel_i_uppdragspart(data, gren, extern)), None


def varningar_i_pr(rot: Path, rev: str = "HEAD^1") -> list[str]:
    """Nya rader i huvudfilen (basen rev mot arbetskopian i rot), som varningar. Går något inte att läsa, eller
    saknar basen huvudfilen: inga."""
    last, fore = _huvudfil_i_rev(rot, rev)
    if not last or fore is None:
        return []
    try:
        efter = json.loads((rot / RELFIL).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return []
    return nya_rader_i_huvudfilen(fore, efter)


def fel_i_uppdragspart(data: dict, gren: str, extern: str | None = None) -> list[str]:
    """Cursor och Kimi bygger bara på uppdrag (Tobias 2026-11-19 och 2026-11-21). En cursor/- eller kimi/-gren ska ha en
    uppdragsrad med just sin gren och byggaren som grenen hör till. Provet hindrar misstag. Att arbetet håller sig inom
    uppdraget avgör granskaren."""
    part = part_for_gren(gren)
    if extern or part not in UPPDRAGSPARTER:
        return []
    for rad in data.get("uppdrag", []):
        if isinstance(rad, dict) and rad.get("gren") == gren and rad.get("byggare") == part:
            return []
    return [f"grenen {gren} saknar en rad under uppdrag med byggare {part}"]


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


def monster_traffar(monster: str, sokvag: str) -> bool:
    """Matchar mönstret sökvägen? Samma betydelse av * och ** som monster_overlappar."""
    return "*" not in sokvag and monster_overlappar(monster, sokvag)


def vem_skriver(data: dict, sokvag: str) -> str:
    """Ett enda svar på vem som får skriva sökvägen: "delade" (uttryckligt undantag som går före ägarmönstren),
    en ägare, eller "ingen". Överlapp mellan ägare fälls av fel_i_omraden."""
    omraden = data.get("omraden", {})
    if sokvag in omraden.get("delade", []):
        return "delade"
    for agare, monster in omraden.items():
        if agare != "delade" and any(monster_traffar(m, sokvag) for m in monster):
            return agare
    return "ingen"


def fel_i_omraden(data: dict) -> list[str]:
    """Mönster under olika ägare får inte överlappa. delade är exakta filsökvägar som går före ägarmönstren."""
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
    """Nästa lediga nummer: högre än varje reservation (även strukna, ett nummer används aldrig igen) och varje fil.
    data är den sammanslagna vyn, så katalogens migrationsrader räknas."""
    tagna = [r["nummer"] for r in data.get("migrationer", []) if isinstance(r, dict) and isinstance(r.get("nummer"), int)]
    return max([FORSTA - 1, *tagna, *pa_disk]) + 1


def main(argv: list[str]) -> int:
    data, kallfel = ladda_med_fel()
    disk = nummer_pa_disk()
    if "--prova" in argv:
        fel = kallfel + fel_i_form(data)
        if not fel:
            fel = fel_mot_filer(data, disk) + fel_i_filnamn(migrationsfiler_pa_disk()) + fel_i_omraden(data)
        for f in fel:
            print("FEL:", f)
        print("RESERVATIONER.json:", "godkänd" if not fel else f"{len(fel)} fel")
        return 1 if fel else 0
    print(nasta_nummer(data, disk))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
