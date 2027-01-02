"""X7 (BYGGPLAN): hjälpen till incidentprovet tests/db/incidentprov_907.sh.

Tre kommandon, bara standardbiblioteket (körs med python3 -I):
  ordning REPO   migrationerna för provets driftlika bas, en per rad ('-' är platsen för 268-fixturen).
  ordning-sen456 REPO  driftens ordning till och med 496, utan 456 (för sen installation).
  lage REPO      fall 1:s läge: 'strikt' eller 'kan_vanta', och skälet.
  bedom REPO     läser provets rader på stdin, skriver utlåtandet och avslutar med 0 (inget rött) eller 1.

Provets rader har formen "x7 <fall> <del> <utfall> <text>": fall är fall1, fall2 eller fall3, del är status, atgard
eller ater (eller sql när ett falls SQL inte gick att köra), utfall är ok, FEL eller DEFEKT.

DEFEKT godtas bara i fall 1, bara i delarna status och atgard och bara båda samtidigt, bara när delen ater är ok, och
bara medan X6 (byggplanens läskvitto) varken är klar i BYGGPLAN.json eller har sin migration i repot. Då står fall 1
som "väntar på X6": det kända felet från 27/11 07:03 är dokumenterat, men fallet räknas aldrig som grönt. När X6 är klar
eller dess migration finns är samma rad rött.
"""
import glob
import json
import os
import re
import sys

FALL = {
    "fall1": "plan godkänd utan läst repo (27/11 07:03)",
    "fall2": "giltigt modellsvar avvisat av formkontrollen (27/11)",
    "fall3": "grön PR utan behörig granskare (27/11 23:32 och rökprovet 28/11)",
}
DELAR = ("status", "atgard", "ater")
VANTAR_DELAR = ("status", "atgard")
RAD = re.compile(r"^x7 (fall[0-9]+) ([a-z]+) (ok|FEL|DEFEKT)(?: (.*))?$")
# Migrationerna från 376 och framåt står inte i scripts/isolerat_prov.py:s listor. bas_ordning med ett högre tal lägger
# dem före listornas migrationer (382 före 364 bryter 364:s källkontroll), så de läggs sist i nummerordning, som i drift.
SIST_FRAN = 376
X6_MIGRATION = "supabase/migrations/[0-9][0-9][0-9]_*repokvitto*.sql"


# 541 byter samma källa som 482. 482 är inte i drift men ligger i basen, och 541 stannar då på sin md5-kontroll. 541 provas
# i stället på basen utan 482, som i driften (tests/db/qa_kravbevis_541.sql). Går 482 i drift ska 541 skrivas om.
UTAN_482 = {"541"}


def ordning(repo):
    sys.path.insert(0, os.path.join(repo, "scripts"))
    import isolerat_prov as ip  # noqa: E402
    rader = [f or "-" for f in ip.bas_ordning(repo, SIST_FRAN)]
    katalog = os.path.join(repo, "supabase", "migrations")
    for f in sorted(os.listdir(katalog)):
        if re.match(r"^[0-9]{3}_.*\.sql$", f) and int(f[:3]) >= SIST_FRAN and f[:3] not in UTAN_482:
            rader.append("supabase/migrations/" + f)
    return _beroenden_efter(rader)


def ordning_sen456(repo):
    """Samma historiska bas som X7, sedan faktisk driftordning fram till 496, utan 456."""
    sys.path.insert(0, os.path.join(repo, "scripts"))
    import isolerat_prov as ip  # noqa: E402
    rader = [f or "-" for f in ip.bas_ordning(repo, SIST_FRAN)]
    katalog = os.path.join(repo, "supabase", "migrations")
    with open(os.path.join(katalog, "STATUS.json"), encoding="utf-8") as fh:
        drift = json.load(fh)["i_drift"]
    suffix = drift[drift.index("376"):drift.index("496") + 1]
    # Även 370, 371, 372 och 375 måste flyttas ur den historiska basen.
    rader = [r for r in rader if _nummer(r) not in set(suffix)]
    befintliga = {_nummer(r) for r in rader}
    for nr in suffix:
        if nr == "456" or nr in befintliga:
            continue
        filer = glob.glob(os.path.join(katalog, nr + "_*.sql"))
        if len(filer) != 1:
            raise ValueError("456: saknad eller tvetydig migrationsfil " + nr)
        rader.append(os.path.relpath(filer[0], repo))
        befintliga.add(nr)
    if [_nummer(r) for r in rader[-len([n for n in suffix if n != "456"]):]] != [n for n in suffix if n != "456"]:
        raise ValueError("456: avvikande driftordning i suffixet")
    return rader


# Migrationer som måste installeras efter en annan, högre numrerad migration.
# 372:s vy läser zeus_projekt_leveranskvitton, som 376 skapar. Den läggs sist,
# som i driften (STATUS.json i_drift). 407 bygger på 410:s källor för 262:s och 388:s självtester (410 i drift
# 2026-12-05) och installeras efter 410. 424 kontrollerar 407:s självtest (vaktkedjan för zeus_stoppvakt) och
# installeras efter 407, som i driften (407 i drift 2026-12-05, 424 efter 417). 427 kräver 424 (och vaktar 424:s
# självtest) och installeras efter 424. 447 kontrollerar i sin tur källorna efter 427.
EFTER = {"372": "376", "407": "410", "424": "407", "427": "424", "447": "427"}


# 456 behöver 427 och fungerar även med 447:s uppdaterade självtester.
EFTER["456"] = "447" if "447" in EFTER else "427"
# 461 kontrollerar även källorna som 456 byter.
EFTER["461"] = "456"


def _nummer(rad):
    namn = os.path.basename(rad)
    return namn[:3] if re.match(r"^[0-9]{3}_", namn) else None


# 464 kontrollerar även källorna som 456 byter.
EFTER["464"] = "456"
# 466 låser 424:s planhinder och kontrollsummorna som 447, 456 och 464 flyttar.
EFTER["466"] = "464"
EFTER["481"] = "466"
# 485 byter källor i 466 (förslagskravet) och 433:s rollpaket efter 452.
EFTER["485"] = "481"
EFTER["472"] = "464"
EFTER["473"] = "472"
EFTER["480"] = "473"
EFTER["486"] = "485" if "485" in EFTER else "481"
# 489 kontrollerar zeus_nasta_plan_lagg som 466 ger (md5 68f7b4c4).
EFTER["489"] = "485"
# 493 lägger en mening i 485:s rollpaket och godtar källan efter 486.
EFTER["493"] = "486"
# 494 byter text i 493:s rollpaket och i 433:s underlag (källan efter 466).
EFTER["494"] = "493"
# 495 lägger en mening i 494:s rollpaket.
EFTER["495"] = "494"
# 496 byter lägets källa och de låsta summorna i 367:s, 424:s och 427:s självtester.
EFTER["496"] = "427"
# 497 byter källor i 426, 472, 475 och 476.
EFTER["497"] = "496"
# 499 lägger produktförslagen (431) i beslutskön.
EFTER["499"] = "497"
# 501 tar bort kortet "Byggorder stoppad" (185, 249), så att 339 och 367 tar delen själva.
EFTER["501"] = "499"
# 505 byter text i 433:s beställning (källan efter 466) och i underlaget efter 494.
EFTER["505"] = "495"
# 506 byter källor i 230, 261, 383, 489 och 497. incidentprov_907.sh installerar den sist, efter de prov som
# återställer 475, 485, 489 och 497 (deras återställningar kräver källorna före 506).
EFTER["506"] = "505"
# 504 följer driftordningen efter 506.
EFTER["504"] = "506"
# M2 kräver 466:s testklassning och M1 via 464/456.
EFTER["510"] = "466"
# 507 byter en gräns i 476. incidentprov_907.sh installerar den efter 476:s prov, som återställer 476.
EFTER["507"] = "506"
# 511 byter larmtyp i 476:s morgonvakt och kräver 507.
EFTER["511"] = "507"
# 508 lägger en trigger på zeus_byggorder och kräver 501. Den installeras också sist, efter 506.
EFTER["508"] = "506"
# 513 ändrar 508:s kort och 339:s svar.
EFTER["513"] = "508"
# 515 byter funktioner från 508 och 513. Den kräver inte 514.
EFTER["515"] = "513"
# 510 följer 506 i den ordnade basen. 516 behöver båda.
EFTER["516"] = "510"
# 517 byter 390:s läsning av leveranskvitton och kräver 466:s publiceringskontroll i kvittot.
EFTER["517"] = "466"
# 520 byter källor från 273, 363 och 428 och läggs sist.
EFTER["520"] = "516"
# 514 läggs efter 520: 515–517 och 520 är före den i driftordningen.
EFTER["514"] = "520"
# 521 hänger på 513:s svep och läser 515:s stoppkoder. Den läggs sist, efter 514.
EFTER["521"] = "514"
EFTER["522"] = "526"  # Bevara utskickets kampanjkontroll.
# 523 byter källor från 508, 513, 515 och 521.
EFTER["523"] = "521"
# 524 byter funktioner från 425 och 433.
EFTER["524"] = "523"
# 527 pausar plan-ja i 408, 426 och 433. Den läggs efter 524, så att äldre prov ser vägarna som förut.
EFTER["527"] = "524"
# 519 prövas efter 527 enligt driftordningen.
EFTER["519"] = "527"
# Insamlingen ska vara avstängd under tidigare prov.
EFTER["518"] = "519"
# 533 byter mergevakten och tre självtester och läggs sist.
EFTER["533"] = "518"
# 531 byter 415:s väckning och provas sist.
EFTER["531"] = "533"
# 532 byter summor i 519:s kedja och läggs efter 531.
EFTER["532"] = "531"
EFTER["534"] = "532"
EFTER["536"] = "534"
EFTER["537"] = "536"
EFTER["535"] = "537"
EFTER["540"] = "535"
EFTER["539"] = "540"
# 538 lägger leadregistret och kräver 476.
EFTER["538"] = "539"
# 502 byter betalningsvillkoret i 400 och kräver källan efter 509.
EFTER["502"] = "509"


def _beroenden_efter(rader):
    """Flytta varje migration i EFTER sist, när den annars skulle komma före sitt beroende."""
    rader = list(rader)
    for nr, efter in EFTER.items():
        i = next((k for k, r in enumerate(rader) if _nummer(r) == nr), None)
        j = next((k for k, r in enumerate(rader) if _nummer(r) == efter), None)
        if i is None or j is None or i > j:
            continue
        rader.append(rader.pop(i))
    return rader


def lage(repo):
    """('strikt', skäl) när X6 är klar i planen eller dess migration finns, annars ('kan_vanta', skäl)."""
    filer = sorted(os.path.relpath(f, repo) for f in glob.glob(os.path.join(repo, X6_MIGRATION)))
    if filer:
        return "strikt", "X6:s migration finns (" + ", ".join(filer) + ")"
    try:
        with open(os.path.join(repo, "docs", "zeus", "BYGGPLAN.json"), encoding="utf-8") as fh:
            plan = json.load(fh)
        x6 = next(u for u in plan["uppgifter"] if u.get("id") == "X6")
    except (OSError, ValueError, KeyError, TypeError, AttributeError, StopIteration):
        # Utan en läsbar plan finns inget belägg för att fall 1 får vänta.
        return "strikt", "BYGGPLAN.json saknar en läsbar rad för X6"
    if x6.get("status") in ("klar", "struken"):
        return "strikt", "X6 står som " + x6["status"] + " i BYGGPLAN.json"
    return "kan_vanta", "X6 står som " + str(x6.get("status")) + " i BYGGPLAN.json och dess migration finns inte"


def bedom(rader, lage_varde):
    """(exitkod, utskrift) för provets rader. Exitkod 1 när något fall är rött."""
    sett, fel = {}, {f: [] for f in FALL}
    for rad in rader:
        rad = rad.rstrip("\n")
        if not rad.startswith("x7 "):
            continue
        m = RAD.match(rad)
        if not m or m.group(1) not in FALL or (m.group(2) not in DELAR and m.group(2) != "sql"):
            fel.setdefault("okänt", []).append("okänd rad: " + rad[:200])
            continue
        fall, del_, utfall, text = m.group(1), m.group(2), m.group(3), m.group(4) or ""
        if del_ == "sql":
            fel[fall].append("SQL:en gick inte att köra: " + text[:300])
            continue
        if (fall, del_) in sett:
            fel[fall].append(del_ + " står två gånger")
            continue
        sett[(fall, del_)] = (utfall, text)
    vantar = False
    ut = []
    for fall, namn in FALL.items():
        f = list(fel[fall])
        for del_ in DELAR:
            if (fall, del_) not in sett:
                f.append(del_ + " saknas")
        utfall = {d: sett.get((fall, d), ("saknas", ""))[0] for d in DELAR}
        for d in DELAR:
            if utfall[d] == "FEL":
                f.append(d + ": " + sett[(fall, d)][1][:300])
        defekt = [d for d in DELAR if utfall[d] == "DEFEKT"]
        fall_vantar = False
        if defekt:
            if fall != "fall1":
                f.append("DEFEKT godtas bara i fall 1: " + ", ".join(defekt))
            elif tuple(defekt) != VANTAR_DELAR or utfall["ater"] != "ok":
                f.append("det kända felet ska synas i både status och atgard, och ater ska vara ok ("
                         + ", ".join(d + " " + utfall[d] for d in DELAR) + ")")
            elif lage_varde[0] != "kan_vanta":
                f.append("felet från 27/11 07:03 finns kvar fast " + lage_varde[1])
            else:
                fall_vantar = True
        if f:
            ut.append("X7 %s (%s): RÖTT: %s" % (fall, namn, "; ".join(f)))
        elif fall_vantar:
            vantar = True
            ut.append("X7 %s (%s): VÄNTAR PÅ X6, inte grönt: %s (%s)" % (fall, namn, sett[(fall, "status")][1][:300], lage_varde[1]))
        else:
            ut.append("X7 %s (%s): grönt" % (fall, namn))
    for x in fel.get("okänt", []):
        ut.append("X7: RÖTT: " + x)
    roda = sum(1 for r in ut if ": RÖTT" in r)
    grona = sum(1 for r in ut if r.endswith(": grönt"))
    ut.append("X7: %d av %d fall gröna%s%s" % (grona, len(FALL), ", 1 väntar på X6 (inte grönt)" if vantar else "",
                                            ", %d rött" % roda if roda else ""))
    return (1 if roda else 0), "\n".join(ut)


def main(argv):
    if len(argv) != 3 or argv[1] not in ("ordning", "ordning-sen456", "lage", "bedom"):
        print("användning: x7_lage.py ordning|ordning-sen456|lage|bedom REPO", file=sys.stderr)
        return 2
    repo = argv[2]
    if argv[1] == "ordning":
        print("\n".join(ordning(repo)))
        return 0
    if argv[1] == "ordning-sen456":
        print("\n".join(ordning_sen456(repo)))
        return 0
    if argv[1] == "lage":
        print("%s: %s" % lage(repo))
        return 0
    kod, text = bedom(sys.stdin.read().splitlines(), lage(repo))
    print(text)
    return kod


if __name__ == "__main__":
    sys.exit(main(sys.argv))
