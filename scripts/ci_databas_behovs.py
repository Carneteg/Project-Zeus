"""Snabbspår i CI: behöver den här körningen databaskedjan (jobbet databas i kontrakt.yml)?

Kedjan med alla migrationer och självtester tar 60–70 minuter. En pull request som bara ändrar filer som
kedjan aldrig läser (samordningsdata, ägarbeslut, driftkvitton, Kommandobryggan, projektmallen) behöver den inte.
Jobbet körs ändå och slutar med success, så kvalitetskvittot (scripts/kvalitet.py) och auto-mergen
(scripts/auto_merge.py) ser samma kontroller som förut. Bara de dyra stegen hoppas över.

Regler, i den här ordningen:
- Allt som inte är pull_request (push till main, natten) kör alltid hela kedjan.
- Går diffen inte att läsa, eller är den tom, körs hela kedjan.
- Hela kedjan körs om minst en ändrad fil ligger utanför SAKRA.

Skriver "databas=true" eller "databas=false" till GITHUB_OUTPUT och en förklarande rad till stdout.
"""
from __future__ import annotations

import fnmatch
import os
import subprocess
import sys

# Filer som tests/db/*, tests/db/selftest.sh och scripts/isolerat_prov.py aldrig läser (kontrollerat
# 2026-11-24 med git grep i tests/db och scripts/isolerat_prov.py). docs/reviews/ i övrigt är inte med:
# flera prov läser SQL därifrån (tests/db/725, nightly_isolation_probe.py, cockpit_grindar_lasprov.py).
SAKRA = (
    "docs/zeus/*",
    "docs/LESSONS.md",
    "docs/reviews/MIGRATION-*-DRIFT-*.md",
    "supabase/migrations/STATUS.json",
    "supabase/migrations/DRIFT_JA.json",
    "sites-admin/*",
    "admin/*",
    "projektmall/*",
    "tests/vaxel-eval/*",
)


def sakker(sokvag: str) -> bool:
    # fnmatch låter * matcha snedstreck, så "docs/zeus/*" täcker alla nivåer under mappen.
    return any(fnmatch.fnmatchcase(sokvag, m) for m in SAKRA)


def beslut(handelse: str, filer: list[str] | None) -> tuple[bool, str]:
    if handelse != "pull_request":
        return True, f"händelsen är {handelse or 'okänd'}: hela databaskedjan körs"
    if not filer:
        return True, "diffen kunde inte läsas eller är tom: hela databaskedjan körs"
    utanfor = [f for f in filer if not sakker(f)]
    if utanfor:
        return True, f"{len(utanfor)} ändrade filer kan påverka databaskedjan (t.ex. {utanfor[0]}): hela kedjan körs"
    return False, f"alla {len(filer)} ändrade filer ligger utanför databaskedjan: de dyra stegen hoppas över"


def andrade_filer(cwd: str | None = None) -> list[str] | None:
    # På en pull request är HEAD mergecommiten och HEAD^1 basen (checkout med fetch-depth 2).
    # --no-renames: en flytt syns som både borttagen och ny sökväg, så en fil som kedjan läser inte kan flyttas
    # in i en säker mapp utan att kedjan körs. -z: sökvägar med å, ä och ö kommer ociterade.
    try:
        ut = subprocess.run(["git", "diff", "-z", "--no-renames", "--name-only", "HEAD^1", "HEAD"], check=True,
                            capture_output=True, text=True, timeout=60, cwd=cwd).stdout
    except (subprocess.SubprocessError, OSError):
        return None
    return [r for r in ut.split("\0") if r]


def main() -> int:
    handelse = os.environ.get("GITHUB_EVENT_NAME", "")
    filer = andrade_filer() if handelse == "pull_request" else None
    kor, motiv = beslut(handelse, filer)
    print(motiv)
    utfil = os.environ.get("GITHUB_OUTPUT")
    if not utfil:
        # I Actions måste beslutet skrivas; annars ska jobbet falla synligt, inte hoppa över tyst.
        return 1 if os.environ.get("GITHUB_ACTIONS") == "true" else 0
    with open(utfil, "a", encoding="utf-8") as f:
        f.write(f"databas={'true' if kor else 'false'}\n")
    if not kor:
        print(f"::notice title=Snabbspår::Databaskedjan kördes inte: {motiv}")
        sammanfattning = os.environ.get("GITHUB_STEP_SUMMARY")
        if sammanfattning:
            with open(sammanfattning, "a", encoding="utf-8") as f:
                f.write(f"**Snabbspår:** databaskedjan kördes inte på den här PR-headen. {motiv}.\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
