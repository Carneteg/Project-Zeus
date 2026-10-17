"""Utskick (migration 079): företag ur SCB:s företagsregister.

SCB:s API för företagsregistret är avgiftsfritt sedan 2025-06-26. Åtkomst
kräver att ägaren godkänner användarvillkoren och får ett certifikat
(scbforetag@scb.se). Anropen görs med ömsesidig TLS: certifikat och nyckel
som PEM-filer på workerns dator (ZEUS_SCB_CERT och ZEUS_SCB_KEY i workerns
.env, aldrig i en chatt). Adressen är inställningen utskick.scb_bas_url.

Fältmappningen är isolerad i fraga() och tolka(). Den bygger på SCB:s
sök-API (HamtaForetag med Kategorier och variabler) och kontrolleras mot
SCB:s fältlista när åtkomsten finns, eftersom SCB:s nya API kom i september
2026. Enskilda firmor filtreras bort här, och databasen spärrar dem igen.
"""
import json
import ssl
import urllib.request

TIMEOUT_S = 30
MAX_ANTAL = 50

# SCB:s koder för juridisk form som är juridiska personer Zeus får kontakta:
# 49 övriga aktiebolag, 31 handels- och kommanditbolag, 51 ekonomiska
# föreningar. 10 (fysiska personer, enskild näringsidkare) är aldrig tillåten.
TILLATNA_FORMER = ("49", "31", "51")
FORMNAMN = {"49": "Aktiebolag", "31": "Handelsbolag/kommanditbolag", "51": "Ekonomisk förening"}

# Tänkbara fältnamn i SCB:s svar (kontrolleras mot SCB:s fältlista).
FALT = {
    "orgnr": ("PeOrgNr", "OrgNr", "Organisationsnummer", "organisationsnummer"),
    "foretag": ("Företagsnamn", "Foretagsnamn", "Namn", "namn"),
    "form": ("Juridisk form, kod", "JuridiskForm", "juridisk_form"),
    "sni": ("Bransch_1, kod", "Bransch1", "SNI", "sni"),
    "storlek": ("Storleksklass, kod", "Storleksklass", "storleksklass"),
    "ort": ("PostOrt", "Postort", "ort"),
    "webbplats": ("Webbadress", "Hemsida", "webbplats"),
}


def fraga(filter_, antal):
    """Sökningens kropp ur kampanjens SCB-filter (målgruppens fält scb)."""
    f = filter_ or {}
    former = [str(x) for x in (f.get("juridisk_form") or TILLATNA_FORMER) if str(x) in TILLATNA_FORMER]
    kategorier = [{"Kategori": "Juridisk form", "Kod": former or list(TILLATNA_FORMER)}]
    if f.get("sni"):
        kategorier.append({"Kategori": "Bransch", "Kod": [str(x) for x in f["sni"]][:20]})
    if f.get("storlek"):
        kategorier.append({"Kategori": "Storleksklass", "Kod": [str(x) for x in f["storlek"]][:10]})
    return {"Företagsstatus": "1", "Registreringsstatus": "1", "Kategorier": kategorier,
            "MaxAntal": max(1, min(int(antal or 10), MAX_ANTAL))}


def _falt(rad, namn):
    for k in FALT[namn]:
        v = rad.get(k)
        if v not in (None, ""):
            return str(v).strip()
    return None


def normalisera_orgnr(v):
    siffror = "".join(c for c in (v or "") if c.isdigit())
    if len(siffror) == 12 and siffror.startswith("16"):
        siffror = siffror[2:]
    return f"{siffror[:6]}-{siffror[6:]}" if len(siffror) == 10 else None


def tolka(svar, kontaktade=()):
    """SCB:s svar till företag Zeus får kontakta: juridisk person (inte ett
    personnummer, tillåten juridisk form) och inte redan i kampanjen."""
    rader = svar if isinstance(svar, list) else (svar or {}).get("Foretag") or (svar or {}).get("foretag") or []
    redan = {"".join(c for c in str(x) if c.isdigit())[-10:] for x in kontaktade}
    ut = []
    for rad in rader:
        if not isinstance(rad, dict):
            continue
        orgnr = normalisera_orgnr(_falt(rad, "orgnr"))
        form = (_falt(rad, "form") or "").split(" ")[0]
        if not orgnr or orgnr[2] in "01" or form not in TILLATNA_FORMER:
            continue
        if orgnr.replace("-", "") in redan:
            continue
        ut.append({"orgnr": orgnr, "foretag": _falt(rad, "foretag") or "", "bolagsform": FORMNAMN[form],
                   "sni": _falt(rad, "sni"), "storlek": _falt(rad, "storlek"), "ort": _falt(rad, "ort"),
                   "webbplats": _falt(rad, "webbplats")})
    return ut


class ScbKlient:
    def __init__(self, bas_url, cert, key):
        if not (bas_url or "").startswith("https://"):
            raise ValueError("utskick.scb_bas_url saknas eller är inte https")
        self.bas_url = bas_url.rstrip("/")
        self.ctx = ssl.create_default_context()
        self.ctx.load_cert_chain(certfile=cert, keyfile=key)

    def sok(self, filter_, antal, kontaktade=()):
        data = json.dumps(fraga(filter_, antal)).encode("utf-8")
        req = urllib.request.Request(self.bas_url + "/api/Je/HamtaForetag", data=data, method="POST",
                                     headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=TIMEOUT_S, context=self.ctx) as res:
            return tolka(json.loads(res.read().decode("utf-8")), kontaktade)
