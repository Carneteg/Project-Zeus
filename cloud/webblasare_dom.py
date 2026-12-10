"""Webbläsarprovets egen process (cloud/projektpr.py, webblasarprov).

Öppnar en adress i Chrome via Playwright, låter sidans skript köra i högst en verklig tidsbudget och skriver den
färdiga DOM:en till stdout. Till stderr skrivs ohanterade skriptfel (en rad per fel, i samma form som Chromes logg,
så att projektpr.OHANTERAT känner igen dem) och sist en rad med de värdar vars anrop aldrig svarade inom budgeten.

Ersätter Chromes --dump-dom --virtual-time-budget: där står den virtuella tiden still så länge ett nätanrop väntar,
så en värd som aldrig svarar (2026-12-08: HaV:s API från molnet) gav ingen sida alls. Här läses DOM:en när budgeten
är slut, oavsett vad som fortfarande väntar.

Anropas av projektpr med en tom miljö (bara PATH och HOME) och en hård tidsgräns runt hela processgruppen.
Argument: <chrome> <adress> <budget_ms> <user-agent>. Kod 0 med DOM på stdout, kod 2 när sidan inte nåddes och kod 3 när webbläsaren kastade.
"""
import sys
import time
from urllib.parse import urlsplit

SVARADE_INTE = 'ZEUS-SVARADE-INTE:'
LUGN_S = 3.0  # efter nätvila: en stund för skript som ritar med setTimeout (inom budgeten)
MAX_VARDAR = 10


def vard(url):
    try:
        return urlsplit(url).hostname or '?'
    except ValueError:
        return '?'


def fel_rad(fel):
    """Ett ohanterat skriptfel som en rad som projektpr.OHANTERAT räknar."""
    namn = str(getattr(fel, 'name', '') or '')
    meddelande = str(getattr(fel, 'message', '') or fel)[:300].replace('\n', ' ')
    return f'[pageerror] Uncaught {namn if namn.endswith("Error") else "exception"}: {meddelande}'


def oppna(binar, url, budget_s, ua, *, playwright=None, klocka=time.monotonic, vantar=None, felrader=None):
    """-> (dom eller None, felrader, värdar som inte svarade). playwright kan bytas i prov. vantar och felrader
    fylls under körningen, så att anroparen har dem även om webbläsaren kastar."""
    if playwright is None:
        from playwright.sync_api import sync_playwright as playwright
    vantar = {} if vantar is None else vantar
    felrader = [] if felrader is None else felrader
    dom = None
    start = klocka()
    slut = start + budget_s  # sätts om när sidan finns: webbläsarens start räknas inte in i sidans budget

    def kvar_ms():
        return max(1, int((slut - klocka()) * 1000))

    uppe_s = 0.0

    with playwright() as pw:
        # Sandboxen på, som när Chrome startades direkt: Playwrights standard är --no-sandbox.
        webblasare = pw.chromium.launch(executable_path=binar, headless=True, chromium_sandbox=True,
                                        args=['--disable-gpu', '--no-first-run', '--no-default-browser-check',
                                              '--disable-extensions'])
        try:
            sida = webblasare.new_context(user_agent=ua).new_page()
            uppe_s = klocka() - start
            slut = klocka() + budget_s
            sida.on('request', lambda r: vantar.__setitem__(r, vard(r.url)))
            sida.on('requestfinished', lambda r: vantar.pop(r, None))
            sida.on('requestfailed', lambda r: vantar.pop(r, None))
            sida.on('pageerror', lambda e: felrader.append(fel_rad(e)))
            try:
                sida.goto(url, wait_until='commit', timeout=kvar_ms())
            except Exception as exc:  # Själva adressen svarade inte inom budgeten.
                felrader.append(f'[webblasare] sidan öppnades inte: {type(exc).__name__} (start {uppe_s:.1f} s, '
                                f'budget {budget_s:.0f} s)')
                return None, felrader, sorted(set(vantar.values()))[:MAX_VARDAR]
            vilade = False
            for lage in ('load', 'networkidle'):
                if klocka() >= slut:
                    break
                try:
                    sida.wait_for_load_state(lage, timeout=kvar_ms())
                    vilade = lage == 'networkidle'
                except Exception:  # Tiden tog slut: sidan läses som den är.
                    break
            if vilade and klocka() < slut:
                sida.wait_for_timeout(min(LUGN_S, slut - klocka()) * 1000)
            dom = sida.content()
        finally:
            webblasare.close()
    return dom, felrader, sorted(set(vantar.values()))[:MAX_VARDAR]


def main(argv):
    if len(argv) != 5:
        print('användning: webblasare_dom.py <chrome> <adress> <budget_ms> <user-agent>', file=sys.stderr)
        return 64
    binar, url, budget_ms, ua = argv[1:]
    vantar, felrader = {}, []
    try:
        dom, felrader, vardar = oppna(binar, url, int(budget_ms) / 1000, ua, vantar=vantar, felrader=felrader)
    except Exception as exc:  # Webbläsaren startade inte eller sidan gick inte att läsa: ingen sida, men en orsak.
        for rad in felrader:
            print(rad, file=sys.stderr)
        print(f'[webblasare] {type(exc).__name__}: {str(exc)[:300]}'.replace('\n', ' '), file=sys.stderr)
        print(SVARADE_INTE + ','.join(sorted(set(vantar.values()))[:MAX_VARDAR]), file=sys.stderr)
        return 3
    for rad in felrader:
        print(rad, file=sys.stderr)
    print(SVARADE_INTE + ','.join(vardar), file=sys.stderr)
    if dom is None:
        return 2
    sys.stdout.write(dom)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
