"""Visuell granskning av en projektsajt före publicering (Tobias 2026-10-17,
arbetssätt från ChatGPT:s analys av en video om DS Factory; ingen kod därifrån).

Bygger på röktestet (rokprov.py): samma lokala server på 127.0.0.1, samma
Chromium och samma spärr för alla anrop utåt. Varje sida laddas i två vyer,
desktop (1280x800) och mobil (390x844, pekskärm), och kontrolleras
deterministiskt. Fel stoppar publiceringen; varningar följer med resultatet
och till granskaren, som går via växeln inom uppdragets budget.

  fel        sidan saknar viewport för mobilen eller är bredare än skärmen, en bild laddas inte, köpknappen till
             Stripe syns inte i en vy, sidan är tom (med eller utan JavaScript,
             laddningsläget), mallrester som {{ }}, undefined eller NaN syns
             (tomt läge), eller ett lösenordsfält (inloggade roller ingår inte
             i ett projekts mandat).
  varningar  ingen synlig rubrik, små tryckytor eller liten text på mobilen,
             en laddningsindikator som syns kvar, platshållartext, fält som
             samlar in persondata, och 404.html som saknas eller inte länkar hem
             (felläget).

Skärmbilderna sparas utanför arbetskopian, i en mapp per projekt och commit,
och resultatet (filnamn, sha256, storlek) sparas som ett verifierat steg (101).
Sajten är statisk och kontrollerad för hemligheter innan detta körs, fälten är
tomma och inget hämtas utifrån, så bilderna innehåller varken hemligheter
eller persondata.
"""
import functools
import hashlib
import http.server
import re
import threading
from pathlib import Path

import rokprov

VYER = {
    "desktop": {"viewport": {"width": 1280, "height": 800}},
    "mobil": {"viewport": {"width": 390, "height": 844}, "device_scale_factor": 2, "is_mobile": True, "has_touch": True},
}
MAX_SIDOR = 20
MAX_SKARMSIDOR = 5
MAX_FEL = 20
MAX_VARNINGAR = 30
MIN_TEXT = 20
MIN_TRYCKYTA = 24  # px, WCAG 2.2 2.5.8 (AA)
MIN_TEXTSTORLEK = 12  # px

_MATNING = r"""() => {
  const syns = e => { const r = e.getBoundingClientRect(), s = getComputedStyle(e);
    return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none' && parseFloat(s.opacity) > 0; };
  const text = ((document.body && document.body.innerText) || '').trim();
  const kop = [...document.querySelectorAll('a[href]')].filter(a => /^https:\/\/(buy|checkout)\.stripe\.com\//.test(a.href));
  const egenText = e => [...e.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
  return {
    bredd: document.scrollingElement.scrollWidth, text: text.length,
    viewport: !!document.querySelector('meta[name="viewport"][content*="width=device-width"]'),
    rubrik: [...document.querySelectorAll('h1')].some(syns),
    bilder: [...document.images].filter(i => i.complete && i.naturalWidth === 0).map(i => i.getAttribute('src') || '?').slice(0, 5),
    kop: kop.length, kop_syns: kop.filter(syns).length,
    sma_ytor: [...document.querySelectorAll('a[href], button, input, select, textarea')].filter(syns)
      .filter(e => { const r = e.getBoundingClientRect(); return r.width < %(yta)d || r.height < %(yta)d; }).length,
    liten_text: [...document.querySelectorAll('p, li, a, span, td, label, button')].filter(syns).filter(egenText)
      .filter(e => parseFloat(getComputedStyle(e).fontSize) < %(text)d).length,
    rester: [...new Set(text.match(/\{\{|\}\}|\bundefined\b|\bNaN\b|\[object Object\]/g) || [])].slice(0, 3),
    platshallare: /lorem ipsum|\bTODO\b/i.test(text),
    laddar: [...document.querySelectorAll('[aria-busy="true"], .spinner, .loading, .laddar')].filter(syns).length,
    losenord: document.querySelectorAll('input[type=password]').length,
    persondata: document.querySelectorAll('input[type=email], input[type=tel], input[name*=personnummer i]').length,
    hem: [...document.querySelectorAll('a[href]')].some(a => /^(\/|\.\/|index\.html|\.\.\/)?(index\.html)?$/.test(a.getAttribute('href') || 'x')),
  };
}""" % {"yta": MIN_TRYCKYTA, "text": MIN_TEXTSTORLEK}


def bedom(rel, vy, m):
    """En sidas mätning i en vy som (fel, varningar). Ren funktion, testad utan webbläsare."""
    fel, varn = [], []
    namn = f"{rel} ({vy})"
    if vy == "mobil" and not m.get("viewport"):
        fel.append(f"{namn}: saknar <meta name=\"viewport\" content=\"width=device-width\">; mobilen visar en förminskad desktopsida")
    if m.get("bredd", 0) > m.get("skarm", 0) + 1:
        fel.append(f"{namn}: sidan är bredare än skärmen ({m['bredd']} px > {m['skarm']} px)")
    for src in m.get("bilder") or []:
        fel.append(f"{namn}: bilden {str(src)[:80]} laddas inte")
    if m.get("kop") and not m.get("kop_syns"):
        fel.append(f"{namn}: köpknappen till Stripe syns inte")
    if m.get("text", 0) < MIN_TEXT:
        fel.append(f"{namn}: sidan är tom")
    if m.get("rester"):
        fel.append(f"{namn}: mallrester syns ({', '.join(m['rester'])})")
    if m.get("losenord"):
        fel.append(f"{namn}: ett lösenordsfält; inloggade roller ingår inte i projektets mandat")
    if not m.get("rubrik"):
        varn.append(f"{namn}: ingen synlig rubrik (h1)")
    if vy == "mobil" and m.get("sma_ytor"):
        varn.append(f"{namn}: {m['sma_ytor']} tryckytor är mindre än {MIN_TRYCKYTA} px")
    if vy == "mobil" and m.get("liten_text"):
        varn.append(f"{namn}: {m['liten_text']} textstycken är mindre än {MIN_TEXTSTORLEK} px")
    if m.get("laddar"):
        varn.append(f"{namn}: en laddningsindikator syns kvar efter laddningen")
    if m.get("platshallare"):
        varn.append(f"{namn}: platshållartext (lorem ipsum eller TODO)")
    if m.get("persondata") and vy == "desktop":
        varn.append(f"{namn}: {m['persondata']} fält samlar in persondata; kontrollera att det är avsett")
    return fel, varn


def _filnamn(rel, vy):
    return re.sub(r"[^A-Za-z0-9_-]+", "_", rel[:-5] if rel.endswith(".html") else rel).strip("_") + f"-{vy}.png"


def granska(mapp, ut, timeout_s=20, playwright_factory=None):
    """{"ok", "fel", "varningar", "vyer", "sidor", "tillstand", "skarmbilder"}.
    Utan Playwright eller Chromium blir svaret ok: False: ingen publicering
    utan visuell granskning."""
    mapp, ut = Path(mapp).resolve(), Path(ut)
    sidor = [p for p in sorted(mapp.rglob("*.html")) if p.is_file()][:MAX_SIDOR]
    sidor.sort(key=lambda p: (p.name != "index.html" or p.parent != mapp, str(p)))
    svar = {"ok": False, "fel": [], "varningar": [], "vyer": list(VYER), "sidor": len(sidor),
            "tillstand": {}, "skarmbilder": []}
    if not sidor:
        svar["fel"] = ["sajten har inga sidor"]
        return svar
    if playwright_factory is None:
        try:
            from playwright.sync_api import sync_playwright as playwright_factory
        except Exception as e:
            svar["fel"] = [f"Playwright saknas ({e})"]
            return svar
    server = http.server.ThreadingHTTPServer(
        ("127.0.0.1", 0), functools.partial(rokprov._TystHanterare, directory=str(mapp)))
    threading.Thread(target=server.serve_forever, name="zeus-visuell", daemon=True).start()
    bas = f"http://127.0.0.1:{server.server_address[1]}/"
    fel, varn = svar["fel"], svar["varningar"]

    def sida(ctx, rel):
        page = ctx.new_page()
        page.route("**/*", lambda r: r.continue_() if r.request.url.startswith(bas) else r.abort())
        page.goto(bas + rel, wait_until="load", timeout=timeout_s * 1000)
        return page

    try:
        with playwright_factory() as pw:
            try:
                browser = pw.chromium.launch(headless=True)
            except Exception as e:
                fel.append(f"Chromium gick inte att starta ({str(e).splitlines()[0][:160]})")
                return svar
            try:
                for vy, installning in VYER.items():
                    ctx = browser.new_context(**installning, reduced_motion="reduce")
                    try:
                        for i, s in enumerate(sidor):
                            rel = s.relative_to(mapp).as_posix()
                            try:
                                page = sida(ctx, rel)
                                # Bredden jämförs med vyns skärm, inte med en layout som mobilen zoomat ut.
                                m = {**page.evaluate(_MATNING), "skarm": installning["viewport"]["width"]}
                                f, v = bedom(rel, vy, m)
                                fel.extend(f)
                                varn.extend(v)
                                if rel == "404.html" and not m.get("hem"):
                                    varn.append(f"404.html ({vy}): länkar inte tillbaka till startsidan")
                                if i < MAX_SKARMSIDOR:
                                    ut.mkdir(parents=True, exist_ok=True)
                                    fil = ut / _filnamn(rel, vy)
                                    data = page.screenshot(path=str(fil), full_page=True, animations="disabled")
                                    svar["skarmbilder"].append({"sida": rel, "vy": vy, "fil": fil.name,
                                                                "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)})
                                page.close()
                            except Exception as e:
                                fel.append(f"{rel} ({vy}): granskades inte ({str(e).splitlines()[0][:160]})")
                    finally:
                        ctx.close()
                # Laddningsläget: startsidan utan JavaScript ska ändå visa innehållet.
                ctx = browser.new_context(**VYER["mobil"], java_script_enabled=False)
                try:
                    page = sida(ctx, sidor[0].relative_to(mapp).as_posix())
                    text = page.inner_text("body").strip()
                    svar["tillstand"]["utan_js_tecken"] = len(text)
                    if len(text) < MIN_TEXT:
                        fel.append("index.html: sidan är tom utan JavaScript (laddningsläget)")
                except Exception as e:
                    fel.append(f"index.html: laddningsläget granskades inte ({str(e).splitlines()[0][:160]})")
                finally:
                    ctx.close()
            finally:
                browser.close()
    except Exception as e:
        fel.append(f"den visuella granskningen avbröts ({str(e).splitlines()[0][:160]})")
    finally:
        server.shutdown()
        server.server_close()
    svar["tillstand"]["404"] = "finns" if (mapp / "404.html").is_file() else "saknas"
    if svar["tillstand"]["404"] == "saknas":
        varn.append("404.html saknas; besökare som går fel ser Vercels standardsida (felläget)")
    svar["fel"], svar["varningar"] = fel[:MAX_FEL], varn[:MAX_VARNINGAR]
    svar["ok"] = not svar["fel"]
    return svar
