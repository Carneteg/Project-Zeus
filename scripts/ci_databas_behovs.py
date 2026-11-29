"""Behöver den här körningen databaskedjan (jobben databasvag, databasdel och databas i kontrakt.yml)?

Kedjan med alla migrationer och självtester tar 60–75 minuter och var två tredjedelar av Actions-minuterna
(Tobias 2026-11-26: "Bra, jag tycker att vi ändrar github workflows så kostnaden minskar för nu är dne hutlös.
Köär punkt 1-2"). Regeln: kedjan körs på en pull request och vid push till main bara när ändringen rör något som
kedjan läser, och hela kedjan körs varje natt på main.

Det obligatoriska jobbet databas körs alltid och slutar med success; bara kedjans delar (matrisjobbet databasdel)
hoppas över. Kvalitetskvittot (scripts/kvalitet.py, REQUIRED) kräver success, inte skipped, och auto-mergen
(scripts/auto_merge.py, OBLIGATORISKA) kräver att jobbet finns på exakt sha. Ett villkor på det obligatoriska jobbet
eller ett paths-filter på workflowen skulle bryta båda. Skriptet körs i jobbet databasvag, och dess utdata styr
databasdel (if) och det samlande jobbet databas.

Regler, i den här ordningen:
1. Natten (schedule) och varje annan händelse än pull_request och push kör alltid hela kedjan.
2. Går ändringslistan inte att läsa, eller är den tom, körs hela kedjan.
3. En fil som matchar DATABAS (det kedjan läser) kör hela kedjan.
4. En fil som matchar KANDA (kända områden som kedjan inte läser) räknas inte.
5. Allt annat (ny eller okänd toppnivåmapp, filer i roten, andra workflows) kör hela kedjan.

Ändringslistan: på en pull request HEAD^1..HEAD (mergecommiten mot basen, checkout med fetch-depth 2). Vid push
till main samma intervall, men bara när HEAD^1 är pushens before-sha (BEFORE); en push med flera commits, en
force-push eller en ny gren kör hela kedjan.

Skriver "databas=true" eller "databas=false" till GITHUB_OUTPUT och en förklarande rad till stdout.
"""
from __future__ import annotations

import fnmatch
import os
import re
import subprocess
import sys

# Det databaskedjan läser (kontrollerat 2026-11-26 i tests/db/*.sh, *.py och selftest.sh). fnmatch låter * matcha
# snedstreck, så "supabase/*" täcker alla nivåer under mappen. Varje rad: (mönster, varför).
DATABAS = (
    ("supabase/*", "migrationer, återställningar, funktioner och stubbar (ägarens regel)"),
    ("tests/db/*", "självtesterna och proven (ägarens regel)"),
    ("*.sql", "SQL var som helst i repot"),
    ("scripts/isolerat_prov.py", "bas_ordning importeras av tests/db/*.sh (t.ex. fasgrind_357.sh:111)"),
    ("scripts/zeus_drift_godkand.py", "driftflödets torrkörning, samma kedja som isolerat_prov (vid tvekan: kör)"),
    ("scripts/ci_databas_behovs.py", "den här regeln"),
    (".github/workflows/kontrakt.yml", "workflowen själv"),
    ("tests/test_m3m4_scheduler_contract.py", "körs av tests/db/selftest.sh:781"),
    ("tests/fixtures/skyddade_sokvagar_237.json", "läses av tests/db/selftest.sh:704"),
    ("tests/test_board_os.py", "importeras av tests/db/projektanalys_grind_319.py:17"),
    ("cloud/project_context.py", "importeras av worker_v1_2.py:105 och granskning.py:14, som "
                                 "tests/test_board_os.py:30 laddar"),
    ("docs/reviews/nightly-isolation-2026-11-15/*", "nattproberna (tests/db/natt_isolering_322.sh, "
                                                    "tests/test_nightly_isolation.py)"),
    ("docs/reviews/725-textlage-2026-11-13/*", "läses av tests/db/725/probe.py och full_probe.py"),
    ("docs/zeus/skugglage/facit-elpriskollen.json", "facitpunkterna som skuggprov i tests/db/projektledare_377.sh"),
)

# Undantag inom DATABAS som kedjan aldrig läser (kontrollerat 2026-11-24 och igen 2026-11-26 med git grep i tests/db:
# bara strängar i SQL nämner DRIFT_JA.json, ingen läser filerna). Kvitto- och DRIFT_JA-PR:er rör bara dessa.
UNDANTAG = (
    "supabase/migrations/STATUS.json",
    "supabase/migrations/DRIFT_JA.json",
)

# Kända områden som kedjan inte läser, utöver raderna i DATABAS ovan.
KANDA = (
    "docs/*",
    "sites-admin/*",
    "admin/*",
    "projektmall/*",
    "cloud/*",
    "contracts/*",
    "scripts/*",
    "tests/*",
)
# Markdown i roten (README.md, AGENTS.md, CLAUDE.md, OPERATIONS.md). Andra rotfiler, t.ex. worker_v1_2.py och
# modulerna den importerar, laddas av tests/test_board_os.py och kör därför kedjan (regel 5).
ROT_MARKDOWN = re.compile(r"[^/]+\.md")


def kategori(sokvag: str) -> tuple[bool, str]:
    """(kör kedjan, varför) för en ändrad fil."""
    if sokvag in UNDANTAG:
        return False, "undantag: läses inte av kedjan"
    for m, varfor in DATABAS:
        if fnmatch.fnmatchcase(sokvag, m):
            return True, varfor
    if ROT_MARKDOWN.fullmatch(sokvag) or any(fnmatch.fnmatchcase(sokvag, m) for m in KANDA):
        return False, "känt område som kedjan inte läser"
    return True, "okänd sökväg (vid tvekan körs kedjan)"


def beslut(handelse: str, filer: list[str] | None) -> tuple[bool, str]:
    if handelse not in ("pull_request", "push"):
        return True, f"händelsen är {handelse or 'okänd'}: hela databaskedjan körs"
    if not filer:
        return True, "ändringslistan kunde inte läsas eller är tom: hela databaskedjan körs"
    for f in filer:
        kor, varfor = kategori(f)
        if kor:
            return True, f"{f} kan påverka databaskedjan ({varfor}): hela kedjan körs"
    return False, f"alla {len(filer)} ändrade filer ligger utanför databaskedjan: de dyra stegen hoppas över"


def _git(args: list[str], cwd: str | None) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, encoding="utf-8", timeout=60, cwd=cwd).stdout


def andrade_filer(cwd: str | None = None, fore: str | None = None) -> list[str] | None:
    """Ändrade filer i HEAD^1..HEAD, eller None. Med fore (push) bara när HEAD^1 är exakt den sha:n.

    --no-renames: en flytt syns som både borttagen och ny sökväg, så en fil som kedjan läser inte kan flyttas
    in i ett känt område utan att kedjan körs. -z: sökvägar med å, ä och ö kommer ociterade."""
    try:
        if fore is not None:
            if not re.fullmatch(r"[0-9a-f]{40}", fore) or _git(["rev-parse", "HEAD^1"], cwd).strip() != fore:
                return None
        ut = _git(["diff", "-z", "--no-renames", "--name-only", "HEAD^1", "HEAD"], cwd)
    except (subprocess.SubprocessError, OSError, ValueError):  # ValueError: filnamn som inte är giltig UTF-8
        return None
    return [r for r in ut.split("\0") if r]


def main() -> int:
    handelse = os.environ.get("GITHUB_EVENT_NAME", "")
    if handelse == "pull_request":
        filer = andrade_filer()
    elif handelse == "push":
        filer = andrade_filer(fore=os.environ.get("BEFORE", ""))
    else:
        filer = None
    kor, motiv = beslut(handelse, filer)
    print(motiv)
    utfil = os.environ.get("GITHUB_OUTPUT")
    if not utfil:
        # I Actions måste beslutet skrivas; annars ska jobbet falla synligt, inte hoppa över tyst.
        return 1 if os.environ.get("GITHUB_ACTIONS") == "true" else 0
    with open(utfil, "a", encoding="utf-8") as f:
        f.write(f"databas={'true' if kor else 'false'}\n")
    if not kor:
        print(f"::notice title=Databaskedjan::Databaskedjan kördes inte: {motiv}")
        sammanfattning = os.environ.get("GITHUB_STEP_SUMMARY")
        if sammanfattning:
            with open(sammanfattning, "a", encoding="utf-8") as f:
                f.write(f"**Databaskedjan kördes inte** på den här commiten ({handelse}). {motiv}. "
                        "Hela kedjan körs varje natt på main (02:41 UTC).\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
