"""Röktest av en projektsajt före publicering (ADR-002, andra omgången).

Mönstret kommer från granskningen av Playwrights testagenter (microsoft/
playwright, Apache-2.0); ingen kod är kopierad. Två steg, båda lokala:

  statiska_fel   länkar och bilder pekar på filer som finns i mappen, länkar
                 till betalning går bara till Stripe, och index.html har en titel.
  i_webblasare   mappen serveras på 127.0.0.1 och varje sida laddas i Chromium
                 (samma Playwright som browser_controller.py). Fel i konsolen,
                 sidfel och lokala filer som saknas räknas. Alla anrop utanför
                 127.0.0.1 avbryts, så röktestet kontaktar ingenting utåt.

Ett projekt publiceras aldrig utan röktest: saknas Playwright eller Chromium
blir svaret ok: False.
"""
import functools
import http.server
import threading
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit

import sokvagar

MAX_FEL = 20
MAX_SIDOR = 20
TILLATNA_BETALNINGAR = ("https://buy.stripe.com/", "https://checkout.stripe.com/")
LOKALT = ("http://127.0.0.1:",)


class _Lankar(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.lankar, self.titel, self._i_titel = [], "", False

    def handle_starttag(self, tag, attrs):
        for namn, varde in attrs:
            if namn in ("href", "src") and varde:
                self.lankar.append(varde.strip())
        if tag == "title":
            self._i_titel = True

    def handle_endtag(self, tag):
        if tag == "title":
            self._i_titel = False

    def handle_data(self, data):
        if self._i_titel:
            self.titel += data


def _sidor(mapp):
    return sorted(p for p in Path(mapp).rglob("*.html") if p.is_file())[:MAX_SIDOR]


def statiska_fel(mapp):
    """Fel i sajtens html utan webbläsare: trasiga lokala länkar, länkar ut ur
    mappen, betalningar som inte går till Stripe och en titel som saknas."""
    mapp = Path(mapp).resolve()
    fel = []
    if not (mapp / "index.html").is_file():
        return ["index.html saknas"]
    for sida in _sidor(mapp):
        rel = sida.relative_to(mapp).as_posix()
        p = _Lankar()
        try:
            p.feed(sida.read_text(encoding="utf-8", errors="replace"))
        except Exception as e:
            fel.append(f"{rel}: html gick inte att läsa ({e})")
            continue
        if rel == "index.html" and not p.titel.strip():
            fel.append("index.html saknar <title>")
        for lank in p.lankar:
            delar = urlsplit(lank)
            lag = lank.lower()
            if delar.scheme in ("http", "https"):
                if ("stripe" in lag or "checkout" in lag) and not lag.startswith(TILLATNA_BETALNINGAR):
                    fel.append(f"{rel}: betalningslänken {lank[:80]} går inte till Stripe")
                continue
            if delar.scheme in ("mailto", "tel", "data") or lank.startswith("#") or delar.netloc:
                continue
            if delar.scheme:
                fel.append(f"{rel}: länken {lank[:80]} har ett okänt schema")
                continue
            sokvag = unquote(delar.path)
            if not sokvag:
                continue
            mal = (mapp / sokvag.lstrip("/")) if sokvag.startswith("/") else (sida.parent / sokvag)
            if mal.is_dir() or sokvag.endswith("/"):
                mal = mal / "index.html"
            lost = sokvagar.inom(mapp, mal)
            if lost is None:
                fel.append(f"{rel}: länken {lank[:80]} pekar ut ur projektets mapp")
            elif not lost.is_file():
                fel.append(f"{rel}: länken {lank[:80]} pekar på en fil som inte finns")
    return fel[:MAX_FEL]


class _TystHanterare(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def i_webblasare(mapp, timeout_s=20, playwright_factory=None):
    """Varje sida laddas i Chromium från en lokal server. Fel i konsolen,
    sidfel och lokala anrop som misslyckas räknas; anrop utåt avbryts."""
    mapp = Path(mapp).resolve()
    if playwright_factory is None:
        try:
            from playwright.sync_api import sync_playwright as playwright_factory
        except Exception as e:
            return [f"Playwright saknas ({e})"]
    server = http.server.ThreadingHTTPServer(
        ("127.0.0.1", 0), functools.partial(_TystHanterare, directory=str(mapp)))
    trad = threading.Thread(target=server.serve_forever, name="zeus-rokprov", daemon=True)
    trad.start()
    bas = f"http://127.0.0.1:{server.server_address[1]}/"
    fel = []
    try:
        with playwright_factory() as pw:
            try:
                browser = pw.chromium.launch(headless=True)
            except Exception as e:
                return [f"Chromium gick inte att starta ({str(e).splitlines()[0][:160]})"]
            try:
                for sida in _sidor(mapp):
                    rel = sida.relative_to(mapp).as_posix()
                    page = browser.new_page()
                    try:
                        page.route("**/*", lambda route: route.continue_()
                                   if route.request.url.startswith(bas) else route.abort())
                        page.on("console", lambda m, rel=rel: fel.append(f"{rel}: konsolen: {m.text[:160]}")
                                if m.type == "error" and "net::ERR_FAILED" not in m.text else None)
                        page.on("pageerror", lambda e, rel=rel: fel.append(f"{rel}: sidfel: {str(e)[:160]}"))
                        page.on("requestfailed", lambda r, rel=rel: fel.append(f"{rel}: kunde inte hämta {r.url[len(bas):][:80]}")
                                if r.url.startswith(bas) else None)
                        page.on("response", lambda r, rel=rel: fel.append(f"{rel}: {r.status} för {r.url[len(bas):][:80]}")
                                if r.url.startswith(bas) and r.status >= 400 else None)
                        page.goto(bas + rel, wait_until="load", timeout=timeout_s * 1000)
                    except Exception as e:
                        fel.append(f"{rel}: laddades inte ({str(e).splitlines()[0][:160]})")
                    finally:
                        page.close()
                    if len(fel) >= MAX_FEL:
                        break
            finally:
                browser.close()
    except Exception as e:
        fel.append(f"röktestet avbröts ({str(e).splitlines()[0][:160]})")
    finally:
        server.shutdown()
        server.server_close()
    return fel[:MAX_FEL]


def kontrollera(mapp, **kw):
    """Statiska fel först; finns inga körs sidorna i webbläsaren."""
    fel = statiska_fel(mapp)
    if not fel:
        fel = i_webblasare(mapp, **kw)
    return {"ok": not fel, "fel": fel[:MAX_FEL]}
