"""Provbänkens rättning (steg 2 av 3): kör varje modellsvar mot uppgiftens dolda tester.

Det här jobbet har inga nycklar och inget nät. Modellens kod körs aldrig på värden: den skrivs
som en fil i ett tillfälligt träd tillsammans med testerna och körs i samma container som
molnbyggets tester (cloud/sandlada.py: inget nät, skrivskyddat träd, oprivilegierad användare).

Verdiktregeln (efter HarnessRouters docs/harness-verification.md): att anropet avslutades är inte
ett godkännande. Godkänt kräver att svaret innehåller filen och att testerna faktiskt kördes och
gick igenom.

  godkand    filen fanns och alla tester gick igenom
  underkand  modellen svarade, men filen saknas, är för stor, eller testerna föll
  fel        inget svar att rätta (leverantören nekade, anropet var osäkert, taket nåddes)

Indata är data från en opålitlig källa och begränsas innan något körs.
"""
import argparse
import json
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

UPPGIFTER = Path(__file__).resolve().parent / "uppgifter"
KLASSER = ("koda-liten", "koda-stor")
MAX_KOD_BYTES = 50_000
MAX_RADER = 400
TEST_TIMEOUT_S = 60
SCHEMA = "zeus-provbank-resultat-v1"
_ID = re.compile(r"^[a-z0-9][a-z0-9-]{2,60}$")
_NAMN = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:/-]{0,119}$")
_BLOCK = re.compile(r"```[ \t]*([A-Za-z0-9_+-]*)[ \t]*\r?\n(.*?)\r?\n?```", re.S)


class OgiltigIndata(Exception):
    """Svarsfilen följer inte formen. Ingenting rättas."""


def las_uppgifter(katalog=UPPGIFTER):
    """Uppgifterna ur repot, nycklade på id. Bara betrodd kod läser dem."""
    ut = {}
    for fil in sorted(Path(katalog).glob("*.json")):
        u = json.loads(fil.read_text(encoding="utf-8"))
        if (not isinstance(u, dict) or u.get("id") != fil.stem or not _ID.fullmatch(u["id"])
                or u.get("klass") not in KLASSER or u.get("fil") != "losning.py"
                or not all(isinstance(u.get(k), str) and u[k].strip() for k in ("titel", "prompt", "tester"))):
            raise OgiltigIndata("uppgiften %s är ogiltig" % fil.name)
        ut[u["id"]] = u
    if not ut:
        raise OgiltigIndata("inga uppgifter")
    return ut


def kod_ur_svar(text):
    """Filens innehåll ur modellens svar, eller None. Ett python-block går före ett omärkt; finns
    inget kodblock alls räknas hela svaret som filen bara om det ser ut som Python-kod."""
    if not isinstance(text, str) or not text.strip():
        return None
    block = _BLOCK.findall(text)
    for sprak, kod in block:
        if sprak.lower() in ("python", "py", "python3"):
            return kod + "\n"
    for sprak, kod in block:
        if not sprak:
            return kod + "\n"
    if block:
        return None  # bara block på andra språk: ingen fil att rätta
    return text if re.search(r"^(def|class|import|from) ", text, re.M) else None


def _run_tests(tree):
    from cloud import sandlada
    return sandlada.run_tests(tree, "0" * 40, timeout=TEST_TIMEOUT_S)


def ratta_rad(rad, uppgift, run_tests=_run_tests):
    """Utfallet för ett svar. run_tests får ett färdigt träd och ger sandlådans resultat."""
    bas = {k: rad[k] for k in ("uppgift", "klass", "provider", "model")}
    bas.update(kostnad_sek=rad.get("kostnad_sek", 0), anrop_id=rad.get("anrop_id"))
    if rad.get("status") != "svar":
        return {**bas, "utfall": "fel", "orsak": str(rad.get("fel") or "inget svar")[:200], "tester": 0}
    kod = kod_ur_svar(rad.get("text"))
    if kod is None:
        return {**bas, "utfall": "underkand", "orsak": "svaret innehåller ingen fil att rätta", "tester": 0}
    if len(kod.encode("utf-8")) > MAX_KOD_BYTES:
        return {**bas, "utfall": "underkand", "orsak": "filen är större än %d byte" % MAX_KOD_BYTES, "tester": 0}
    if "\x00" in kod:
        return {**bas, "utfall": "underkand", "orsak": "filen innehåller NUL", "tester": 0}
    with tempfile.TemporaryDirectory(prefix="zeus-provbank-") as tmp:
        tree = Path(tmp) / "w"
        (tree / "tests").mkdir(parents=True)
        (tree / uppgift["fil"]).write_text(kod, encoding="utf-8")
        (tree / "tests" / "test_uppgift.py").write_text(uppgift["tester"], encoding="utf-8")
        tree.chmod(0o755)
        resultat = run_tests(tree)
    ok = resultat.get("ok") is True and int(resultat.get("antal") or 0) > 0
    return {**bas, "utfall": "godkand" if ok else "underkand",
            "orsak": "testerna gick igenom" if ok else str(resultat.get("fel") or "testerna föll")[:200],
            "tester": int(resultat.get("antal") or 0)}


def validera_svar(data, uppgifter):
    """Svarsfilens rader, eller OgiltigIndata. Varje (uppgift, leverantör, modell) högst en gång."""
    if (not isinstance(data, dict) or data.get("schema") != "zeus-provbank-svar-v1"
            or not isinstance(data.get("korning"), str) or not re.fullmatch(r"[0-9]{1,19}-[0-9]{1,4}", data["korning"])
            or not isinstance(data.get("rader"), list) or not 0 < len(data["rader"]) <= MAX_RADER):
        raise OgiltigIndata("svarsfilen har fel form")
    sedda = set()
    for rad in data["rader"]:
        if (not isinstance(rad, dict) or rad.get("uppgift") not in uppgifter
                or rad.get("klass") != uppgifter[rad["uppgift"]]["klass"]
                or not all(isinstance(rad.get(k), str) and _NAMN.fullmatch(rad[k]) for k in ("provider", "model"))
                or rad.get("status") not in ("svar", "fel")
                or not isinstance(rad.get("kostnad_sek", 0), (int, float)) or isinstance(rad.get("kostnad_sek", 0), bool)
                or not 0 <= rad.get("kostnad_sek", 0) <= 1000):
            raise OgiltigIndata("en rad i svarsfilen har fel form")
        nyckel = (rad["uppgift"], rad["provider"], rad["model"])
        if nyckel in sedda:
            raise OgiltigIndata("samma uppgift och modell förekommer två gånger")
        sedda.add(nyckel)
    return data["rader"]


def ratta(data, uppgifter=None, run_tests=_run_tests):
    uppgifter = uppgifter or las_uppgifter()
    rader = validera_svar(data, uppgifter)
    return {"schema": SCHEMA, "korning": data["korning"],
            "rader": [ratta_rad(rad, uppgifter[rad["uppgift"]], run_tests) for rad in rader]}


def main(argv=None):
    ap = argparse.ArgumentParser(description="Rätta provbänkens svar i sandlådan. Inga nycklar, inget nät.")
    ap.add_argument("--svar", required=True)
    ap.add_argument("--ut", required=True)
    args = ap.parse_args(argv)
    raw = Path(args.svar).read_bytes()
    if len(raw) > 20_000_000:
        raise OgiltigIndata("svarsfilen är för stor")
    resultat = ratta(json.loads(raw.decode("utf-8")))
    Path(args.ut).write_text(json.dumps(resultat, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    n = len(resultat["rader"])
    print("provbank: %d svar rättade, %d godkända" % (n, sum(r["utfall"] == "godkand" for r in resultat["rader"])))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
