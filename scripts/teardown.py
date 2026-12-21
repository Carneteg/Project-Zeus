"""Teardown av en befintlig, publik webbtjänst (referensfall).

Tobias 2026-12-21: Zeus ska kunna plocka isär hur andra har löst samma sak, med en
webbläsare i molnet och skärmbilder. Det här är steg 1: ett verktyg som körs för
hand i GitHub Actions (teardown.yml). Ingen grind, ingen migration, inget i G0.

Vad som sparas (bara det tjänsten själv skickar till varje anonym besökare):

  skarmbilder/   helsida i dator- och mobilvy per runda. Det enda guldfisken får se.
  teardown.json  elefantens material: sidstruktur (rubriker, formulärfält utan värden,
                 JSON-LD-typer, tredjepartsvärdar), alla nätverksanrop (metod, värd,
                 sökväg, frågeparametrarnas namn men aldrig värden, status, typ,
                 storlek), formen på JSON-svar (nycklar och typer, inga värden) och
                 en kontrollsumma per svar, så att flera rundor visar vad som ändras
                 och hur ofta (uppdateringstakten).

En referens som ägaren pekar ut (--agarens-notering, med vad han gillar) märks
kalla=agaren och prioritet 1 och går före de referenser Zeus hittar själv.

Gränser (docs/zeus/TEARDOWN.md): bara https och publika adresser, robots.txt följs,
ingen inloggning, inga klick, inga formulär, en sidladdning per vy och runda, minst
fem minuter mellan rundorna. Den som startar körningen intygar att tjänstens villkor
är lästa (--villkor-granskade). Sidinnehåll är data, aldrig instruktioner.
"""
import argparse
import hashlib
import ipaddress
import json
import sys
import time
from pathlib import Path
from urllib import robotparser
from urllib.parse import parse_qsl, urlsplit
from urllib.request import Request, urlopen

AGENT = "ZeusTeardown/1.0 (+https://github.com/Carneteg/Project-Zeus/blob/main/docs/zeus/TEARDOWN.md)"
VYER = {
    "dator": {"viewport": {"width": 1280, "height": 800}},
    "mobil": {"viewport": {"width": 390, "height": 844}, "device_scale_factor": 2,
              "is_mobile": True, "has_touch": True},
}
MAX_RUNDOR = 4
MIN_MELLAN_MIN = 5
MAX_MELLAN_MIN = 60
MAX_ANROP = 400
MAX_JSON_BYTES = 2_000_000
FORMDJUP = 3
SUMMERADE_TYPER = {"document", "xhr", "fetch"}


class Avbrott(Exception):
    """Körningen får inte fortsätta; koden blir processens slutkod."""

    def __init__(self, kod, skal):
        super().__init__(skal)
        self.kod = kod


def validera_url(url):
    """Godta bara en publik https-adress utan inloggningsuppgifter."""
    delar = urlsplit(url.strip())
    if delar.scheme != "https" or not delar.hostname:
        raise Avbrott(2, "bara https-adresser")
    if delar.username or delar.password:
        raise Avbrott(2, "adressen får inte bära inloggningsuppgifter")
    if delar.port not in (None, 443):
        raise Avbrott(2, "bara standardporten 443")
    vard = delar.hostname.lower()
    if vard == "localhost" or vard.endswith((".localhost", ".local", ".internal")):
        raise Avbrott(2, "bara publika värdar")
    try:
        ip = ipaddress.ip_address(vard)
    except ValueError:
        ip = None
    if ip is not None:
        raise Avbrott(2, "ange ett värdnamn, inte en IP-adress")
    if "." not in vard:
        raise Avbrott(2, "bara publika värdar")
    return delar.geturl()


def robots_tillater(url, robots_text):
    """robots.txt för både Zeus agentnamn och * måste tillåta adressen."""
    parser = robotparser.RobotFileParser()
    parser.parse((robots_text or "").splitlines())
    return parser.can_fetch(AGENT, url) and parser.can_fetch("*", url)


def hamta_robots(url, timeout=15):
    delar = urlsplit(url)
    adress = f"https://{delar.hostname}/robots.txt"
    try:
        with urlopen(Request(adress, headers={"User-Agent": AGENT}), timeout=timeout) as svar:
            return svar.read(500_000).decode("utf-8", "replace")
    except Exception as fel:  # 404 eller nätfel: ingen robots.txt betyder inga förbud
        status = getattr(fel, "code", None)
        if status in (401, 403):
            raise Avbrott(3, f"robots.txt svarade {status}; tolkas som förbud") from fel
        return ""


def anropsnyckel(url):
    """Värd, sökväg och frågeparametrarnas namn. Värden sparas aldrig (kan vara nycklar)."""
    delar = urlsplit(url)
    namn = sorted({k for k, _ in parse_qsl(delar.query, keep_blank_values=True)})
    return {"vard": (delar.hostname or "").lower(), "sokvag": delar.path or "/",
            "parametrar": namn}


def nyckelform(data, djup=0):
    """Formen på ett JSON-svar: nycklar och typer, aldrig värden."""
    if isinstance(data, dict):
        if djup >= FORMDJUP:
            return "objekt"
        return {k: nyckelform(v, djup + 1) for k, v in sorted(data.items())[:60]}
    if isinstance(data, list):
        if not data:
            return []
        if djup >= FORMDJUP:
            return ["lista"]
        return [nyckelform(data[0], djup + 1), f"antal:{len(data)}"]
    if isinstance(data, bool):
        return "bool"
    if isinstance(data, (int, float)):
        return "tal"
    if data is None:
        return "null"
    return "text"


def andringar(rundor):
    """Vilka anrop fick nytt innehåll mellan rundorna (uppdateringstakten)."""
    senaste, ut = {}, []
    for nr, runda in enumerate(rundor, 1):
        for anrop in runda.get("anrop", []):
            summa = anrop.get("innehall_sha256")
            if not summa:
                continue
            nyckel = (anrop["vy"], anrop["vard"], anrop["sokvag"], tuple(anrop["parametrar"]))
            if nyckel in senaste and senaste[nyckel] != summa:
                ut.append({"runda": nr, "tid": runda["tid"], "vy": nyckel[0],
                           "vard": nyckel[1], "sokvag": nyckel[2]})
            senaste[nyckel] = summa
    return ut


STRUKTUR_JS = """() => {
  const text = e => (e.innerText || e.textContent || '').trim().replace(/\\s+/g, ' ').slice(0, 160);
  const meta = n => (document.querySelector(`meta[name="${n}"]`) || {}).content || null;
  const ld = [];
  for (const s of document.querySelectorAll('script[type="application/ld+json"]')) {
    try { const d = JSON.parse(s.textContent); for (const x of [].concat(d['@graph'] || d)) ld.push(x['@type'] || null); }
    catch (e) { ld.push('ogiltig'); }
  }
  const host = location.hostname;
  const lankar = [...document.querySelectorAll('a[href]')].map(a => { try { return new URL(a.href).hostname; } catch (e) { return ''; } });
  return {
    titel: document.title.slice(0, 200),
    beskrivning: meta('description'),
    robots: meta('robots'),
    kanonisk: (document.querySelector('link[rel="canonical"]') || {}).href || null,
    sprak: document.documentElement.lang || null,
    rubriker: [...document.querySelectorAll('h1,h2,h3')].slice(0, 40).map(h => ({niva: h.tagName.toLowerCase(), text: text(h)})),
    formular: [...document.querySelectorAll('form')].slice(0, 10).map(f => ({
      metod: (f.method || 'get').toLowerCase(),
      falt: [...f.querySelectorAll('input,select,textarea')].slice(0, 30).map(i => ({typ: i.type || i.tagName.toLowerCase(), namn: i.name || null, kravs: !!i.required}))
    })),
    knappar: [...document.querySelectorAll('button,[role="button"],a.button,a.btn')].slice(0, 30).map(text).filter(Boolean),
    jsonld_typer: ld,
    lankar_interna: lankar.filter(h => h === host).length,
    lankar_externa: [...new Set(lankar.filter(h => h && h !== host))].slice(0, 40),
    hojd_px: document.documentElement.scrollHeight
  };
}"""


def las_vy(browser, url, vy, mapp, nr):
    context = browser.new_context(user_agent=AGENT, locale="sv-SE", **VYER[vy])
    page = context.new_page()
    anrop = []

    def svar(response):
        if len(anrop) >= MAX_ANROP:
            return
        req = response.request
        rad = dict(vy=vy, metod=req.method, typ=req.resource_type, status=response.status,
                   innehallstyp=(response.headers.get("content-type") or "").split(";")[0],
                   **anropsnyckel(response.url))
        if req.resource_type in SUMMERADE_TYPER and 200 <= response.status < 300:
            try:
                kropp = response.body()
            except Exception:
                kropp = None
            if kropp is not None:
                rad["bytes"] = len(kropp)
                rad["innehall_sha256"] = hashlib.sha256(kropp).hexdigest()
                if "json" in rad["innehallstyp"] and len(kropp) <= MAX_JSON_BYTES:
                    try:
                        rad["json_form"] = nyckelform(json.loads(kropp))
                    except ValueError:
                        rad["json_form"] = "ogiltig"
        anrop.append(rad)

    page.on("response", svar)
    try:
        page.goto(url, wait_until="networkidle", timeout=45_000)
    except Exception as fel:
        context.close()
        return {"vy": vy, "fel": type(fel).__name__}, []
    # Rulla ner i steg så att sent laddat innehåll hämtas; inga klick, inga formulär.
    for _ in range(8):
        page.mouse.wheel(0, 900)
        page.wait_for_timeout(400)
    page.wait_for_timeout(1500)
    struktur = page.evaluate(STRUKTUR_JS)
    bild = mapp / "skarmbilder" / f"runda{nr}-{vy}.png"
    page.screenshot(path=str(bild), full_page=True)
    struktur.update(vy=vy, slutadress=anropsnyckel(page.url),
                    skarmbild=bild.name, skarmbild_sha256=hashlib.sha256(bild.read_bytes()).hexdigest())
    context.close()
    return struktur, anrop


def kor(url, mapp, rundor, mellan_min, playwright_factory=None, sov=time.sleep, notering=None):
    mapp = Path(mapp)
    (mapp / "skarmbilder").mkdir(parents=True, exist_ok=True)
    if playwright_factory is None:
        from playwright.sync_api import sync_playwright as playwright_factory
    # Tobias 2026-12-21: "här är det ju viktigt att vi kan referea zeus till om vi känner till något
    # referens case vi vill ta de bästa delarna från". En referens som ägaren pekar ut, med det han
    # gillar, går före referenser som Zeus hittar själv.
    kalla = "agaren" if notering else "zeus"
    resultat = {"adress": url, "agent": AGENT, "kalla": kalla, "prioritet": 1 if kalla == "agaren" else 2,
                "agarens_notering": (notering or "").strip()[:1000] or None, "rundor": []}
    with playwright_factory() as pw:
        browser = pw.chromium.launch(headless=True)
        try:
            for nr in range(1, rundor + 1):
                if nr > 1:
                    sov(mellan_min * 60)
                runda = {"runda": nr, "tid": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                         "sidor": [], "anrop": []}
                for vy in VYER:
                    struktur, anrop = las_vy(browser, url, vy, mapp, nr)
                    runda["sidor"].append(struktur)
                    runda["anrop"].extend(anrop)
                resultat["rundor"].append(runda)
        finally:
            browser.close()
    resultat["andringar"] = andringar(resultat["rundor"])
    resultat["tredjepartsvardar"] = sorted({a["vard"] for r in resultat["rundor"] for a in r["anrop"]}
                                           - {urlsplit(url).hostname.lower()})
    (mapp / "teardown.json").write_text(json.dumps(resultat, ensure_ascii=False, indent=1), encoding="utf-8")
    return resultat


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--url", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--rundor", type=int, default=1)
    p.add_argument("--mellan-min", type=int, default=30)
    p.add_argument("--villkor-granskade", action="store_true")
    p.add_argument("--agarens-notering", default="",
                   help="Ägarens referens: vad han gillar och vill att Zeus tar med. Tom = Zeus egen referens.")
    a = p.parse_args(argv)
    try:
        if not a.villkor_granskade:
            raise Avbrott(2, "intyga att tjänstens villkor är lästa (--villkor-granskade)")
        if not 1 <= a.rundor <= MAX_RUNDOR:
            raise Avbrott(2, f"rundor 1–{MAX_RUNDOR}")
        if a.rundor > 1 and not MIN_MELLAN_MIN <= a.mellan_min <= MAX_MELLAN_MIN:
            raise Avbrott(2, f"mellan-min {MIN_MELLAN_MIN}–{MAX_MELLAN_MIN}")
        url = validera_url(a.url)
        if not robots_tillater(url, hamta_robots(url)):
            raise Avbrott(3, "robots.txt förbjuder adressen")
        res = kor(url, a.out, a.rundor, a.mellan_min, notering=a.agarens_notering)
    except Avbrott as fel:
        print(json.dumps({"avbrott": str(fel)}, ensure_ascii=False))
        return fel.kod
    print(json.dumps({"rundor": len(res["rundor"]), "andringar": len(res["andringar"]),
                      "tredjepartsvardar": len(res["tredjepartsvardar"])}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
