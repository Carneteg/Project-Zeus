"""Information i CI: klassar nya och ändrade migrationsfiler med scripts/drift_klassa.py.

Körs av .github/workflows/zeus-drift-lint.yml (sedan 2026-11-26 vid push till main och varje natt, inte på PR;
före merge körs den lokalt med --bas origin/main). Skriptet visar för varje fil om en lågriskpost i DRIFT_JA.json
skulle godtas av driftflödet zeus-drift-godkand (klassaren säger BK-A) eller om Tobias eget ja krävs (BK-C), varför,
och hur filen kan skrivas om för att bli BK-A. Det stoppar aldrig en merge (avslutar alltid med 0).

Mallen för nya migrationer står i docs/zeus/DRIFT.md under "Mall för nya migrationer".

I CI körs skriptet och klassaren från bas-sha (git show $BAS:scripts/... till en tempkatalog, python3 -I) och
pekas på PR:ens utcheckning med --rot. PR:ens egen klassare körs aldrig (granskningen av d847635, P3-7).

Kör: python3 scripts/drift_lint.py --bas <sha>            (filer som ändrats sedan bas)
     python3 -I /tmp/grind/scripts/drift_lint.py --rot . --bas <sha>
     python3 scripts/drift_lint.py supabase/migrations/235_x.sql
"""
import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from scripts import drift_klassa  # noqa: E402

MALL = "docs/zeus/DRIFT.md, avsnittet Mall för nya migrationer"
# Orsak (mönster) -> hur filen kan skrivas för att bli BK-A.
RAD = (
    (r"pg_temp inte står sist|saknar set search_path|search_path som inte är fast",
     "Skriv `set search_path = public, pg_temp` i funktionshuvudet."),
    (r"stängs inte för",
     "Lägg `revoke all on function <namn>(<typer>) from public, anon, authenticated;` efter create function, "
     "med samma signatur. Självtester stängs också för service_role."),
    (r"börjar inte med en ägarkontroll|ny grant till authenticated",
     "Låt kroppen börja med `if not public.is_admin() then raise exception 'zeus_spärr: bara ägaren'; end if;`, "
     "eller ge bara service_role grant."),
    (r"delete",
     "Ta inte bort rader i en funktionskropp. Markera raden (till exempel status = 'arkiverad'), eller lägg "
     "borttagningen i en egen migration som en människa kör (BK-C)."),
    (r"zeus_installningar utan where nyckel",
     "Uppdatera bara en inställning som samma fil lägger in, med `update zeus_installningar set varde = ... where "
     "nyckel = '<nyckel>';`."),
    (r"ägarbeslut",
     "Skriv aldrig i zeus_agarbeslut. Skapa en fråga med zeus_agarbeslut_skapa_v2 i en funktionskropp, eller låt en "
     "människa göra resten (BK-C)."),
    (r"befintliga inställningen|ensam strängliteral|values med literaler|on conflict \(nyckel\)",
     "Lägg in nya inställningar med `insert into zeus_installningar (nyckel, ...) values ('<ny nyckel>', ...) on "
     "conflict (nyckel) do nothing;`. Befintliga inställningar ändras bara av en människa (BK-C)."),
    (r"standardnej: .*(triggern|befintliga tabellen|alter table|unique index|drop index|vyn|schemat)",
     "Standardnej: skriv bara i tabeller som filen skapar, och lägg triggers bara på dem med egna funktioner. Ändringar "
     "av befintliga tabeller, index och vyer utöver add column (utan villkor) kräver en människa (BK-C)."),
    (r"enable row level security",
     "Lägg `alter table <tabell> enable row level security;` i samma fil som `create table`."),
    (r"främmande nyckel",
     "En främmande nyckel mot en befintlig tabell får inte ha on delete/on update och aldrig gå mot en skyddad tabell."),
    (r"comment on",
     "Kommentera bara objekt som filen skapar, eller kolumner som filen lägger till."),
    (r"revoke från authenticated",
     "revoke från authenticated på ett befintligt objekt tar ägarens åtkomst och kräver en människa (BK-C). revoke "
     "från service_role, anon och public är BK-A."),
    (r"request\.jwt\.claims",
     "Sätt claims bara med `set_config('request.jwt.claims', ..., true)` i självtestets återrullade block, och "
     "stäng självtestet med `revoke all ... from public, anon, authenticated, service_role` utan grant."),
    (r"återrullade delen har|zeus_selftest_rollback|skriver utanför den återrullade delen",
     "Självtestets skrivningar ska stå i ett inre `begin ... exception`-block som är rak kod och slutar med "
     "`raise exception 'zeus_selftest_rollback';`."),
    (r"set_config\((zeus\.drift_ja|zeus\.angra)\)",
     "zeus.drift_ja och zeus.angra får aldrig sättas av en migration. Den delen kräver en människa (BK-C)."),
    (r"security_invoker", "Skapa vyn med `with (security_invoker = true)`."),
    (r"set_config", "Använd en ny egen inställning med `set_config(..., true)`, eller sätt och återställ en "
                    "befintlig flagga ur vitlistan (TILLATNA_FLAGGOR, i dag zeus.arbetslage_fn) i en intern funktion "
                    "som stängs med revoke från public, anon och authenticated. Alla andra befintliga flaggor kräver "
                    "en människa (BK-C)."),
    (r"policy", "En policy ska vara `to authenticated` med `public.is_admin()` som eget konjunkt, utan or och utan true."),
    (r"överlagring", "Ge funktionen ett eget namn i stället för en ny signatur på ett befintligt namn."),
    (r"execute", "Använd `execute` bara med en enda strängliteral, eller skriv satsen direkt."),
    (r"nycklar och konton|nödstoppet|totaltaket|skyddat objekt|skyddad tabell|skyddad inställning|trigger på en skyddad",
     "Den här delen kräver alltid en människa (BK-C). Lägg den i en egen migration så att resten kan bli BK-A."),
)


def rad_for(orsak):
    for monster, rad in RAD:
        if re.search(monster, orsak, re.I):
            return rad
    return "Se " + MALL + "."


def andrade_filer(bas):
    if not re.match(r"^[0-9a-f]{7,40}$", bas or ""):
        return None
    r = subprocess.run(["git", "diff", "--name-only", "--diff-filter=AM", "%s...HEAD" % bas, "--",
                        "supabase/migrations/"], cwd=ROOT, capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        return None
    return [ROOT / f for f in r.stdout.split() if drift_klassa.FILNAMN.match(Path(f).name)]


def rapport(filer):
    rader = []
    for f in filer:
        r = drift_klassa.klassa_fil(f)
        rader.append("### %s: %s" % (Path(f).name, r.klass))
        if r.klass == "BK-A":
            rader.append("En lågriskpost i DRIFT_JA.json godtas för filen%s." % (
                " (dataändring: %s)" % "; ".join(r.dataandringar) if r.dataandringar else ""))
        else:
            sedda = set()
            for o in r.orsaker:
                rad = rad_for(o)
                rader.append("- %s" % o)
                if rad not in sedda:
                    rader.append("  - Så blir det BK-A: %s" % rad)
                    sedda.add(rad)
        rader.append("")
    if not filer:
        rader.append("Inga nya eller ändrade migrationsfiler.")
    rader.append("Informationen stoppar inte merge. Mallen: %s." % MALL)
    return "\n".join(rader)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--bas", default=None)
    ap.add_argument("--rot", default=None, help="PR:ens utcheckning (migrationerna och git diff läses där)")
    ap.add_argument("filer", nargs="*")
    a = ap.parse_args(argv)
    if a.rot:
        global ROOT
        ROOT = Path(a.rot).resolve()
        drift_klassa.satt_rot(ROOT)
    filer = [Path(f) for f in a.filer]
    if a.bas:
        hittade = andrade_filer(a.bas)
        if hittade is None:
            print("Kunde inte jämföra med %s; inget klassades." % a.bas)
            return 0
        filer += hittade
    text = rapport(filer)
    print(text)
    sammanfattning = os.environ.get("GITHUB_STEP_SUMMARY")
    if sammanfattning:
        try:
            with open(sammanfattning, "a", encoding="utf-8") as f:
                f.write("## Zeus drift-lint (information)\n\n" + text + "\n")
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # noqa: BLE001 — informationen får aldrig stoppa CI
        print("drift-lint kunde inte köras: %s" % type(e).__name__)
        sys.exit(0)
