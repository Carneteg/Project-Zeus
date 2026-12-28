"""437: flödesprov mot projektets publicerade adress (docs/zeus/KRAVPROV.md, förslag 3).

Databasen (zeus_order_provkrav_400 med 437:s insättning) ger krav {"typ": "flode", "id", "steg": [...]} när spärren
flodesprov.aktiv är på. Efter merge, i samma körning som 400:s innehållsprov, kör molnet varje flöde i Chrome och
lämnar {"flode": {id: sant/falskt}, "flode_orsak": {id: text}} i provets fakta. Databasen bedömer (437 i
zeus_leveranskvitto_innehall_400): ett flöde som inte gick igenom gör kvittot ofullständigt.

Ett steg är ga_till (sökväg på samma värd), klicka (knapp, länk eller text), fyll_i (fält efter etikett eller
platshållare) eller vanta (texten syns). Inga modellanrop, inga nycklar.

Flödena körs i en egen process (python -I cloud/flodesprov.py, JSON på stdin) med tom miljö och en hård tidsgräns
runt hela processgruppen, så att en sida som aldrig blir klar inte kan hänga körningen.
"""
import json
import os
import re
import signal
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit

MAX_FLODEN = 5
MAX_STEG = 8
STEG_MS = 10_000           # per steg
FLODE_S = 60               # per flöde, hela processen får MAX_FLODEN * FLODE_S + 30 s
ID = re.compile(r'^[a-z][a-z0-9_-]{0,62}$')
SOKVAG = re.compile(r'^/[A-Za-z0-9._~/-]{0,200}$')
ADRESS = re.compile(r'^https://[a-z0-9][a-z0-9.-]{1,200}\.[a-z]{2,}$')
GOR = ('ga_till', 'klicka', 'fyll_i', 'vanta')


def floden(krav):
    """Giltiga flöden ur 400:s krav (högst MAX_FLODEN), som databasen gav dem. Ogiltiga hoppas över (databasen
    bedömer dem som brister)."""
    ut = []
    for k in krav if isinstance(krav, list) else []:
        if not (isinstance(k, dict) and k.get('typ') == 'flode' and isinstance(k.get('id'), str)
                and ID.fullmatch(k['id']) and isinstance(k.get('steg'), list) and 1 <= len(k['steg']) <= MAX_STEG):
            continue
        steg = []
        for s in k['steg']:
            if not (isinstance(s, dict) and s.get('gor') in GOR and isinstance(s.get('mal'), str)
                    and 0 < len(s['mal']) <= (201 if s['gor'] == 'ga_till' else 80)):  # som databasens regex
                break
            if s['gor'] == 'ga_till' and not SOKVAG.fullmatch(s['mal']):
                break
            if s['gor'] == 'fyll_i' and not (isinstance(s.get('varde'), str) and len(s['varde']) <= 80):
                break
            steg.append({'gor': s['gor'], 'mal': s['mal'], **({'varde': s['varde']} if s['gor'] == 'fyll_i' else {})})
        else:
            if all(f['id'] != k['id'] for f in ut):
                ut.append({'id': k['id'], 'steg': steg})
        if len(ut) >= MAX_FLODEN:
            break
    return ut


def beskriv(s):
    if s['gor'] == 'ga_till':
        return f"gå till {s['mal']}"
    if s['gor'] == 'fyll_i':
        return f'fyll i "{s["mal"]}"'
    return ('klicka' if s['gor'] == 'klicka' else 'vänta på') + f' "{s["mal"]}"'


def kor(url, krav, *, binar=None, ua=None, run=None, python=sys.executable):
    """{} när kraven saknar flöden; annars {'flode': {id: bool}, 'flode_orsak': {id: text}}. Kastar aldrig."""
    fl = floden(krav)
    if not fl:
        return {}
    bas = (url or '').split('?', 1)[0].rstrip('/')
    nej = {f['id']: False for f in fl}
    if not ADRESS.fullmatch(bas):
        return {'flode': nej, 'flode_orsak': {i: 'adressen är ogiltig' for i in nej}}
    if not binar:
        return {'flode': nej, 'flode_orsak': {i: 'ingen webbläsare i körningen' for i in nej}}
    indata = json.dumps({'bas': bas, 'binar': binar, 'ua': ua or '', 'floden': fl})
    grans = len(fl) * FLODE_S + 30
    try:
        if run is not None:
            kod, ut = run(indata, grans)
        else:
            kod, ut = _barn(python, indata, grans)
    except Exception as exc:  # Processen kunde inte startas: alla flöden underkända, med orsak.
        return {'flode': nej, 'flode_orsak': {i: f'flödesprovet startade inte ({type(exc).__name__})' for i in nej}}
    try:
        svar = json.loads((ut or '').strip().splitlines()[-1])
    except (ValueError, IndexError):
        svar = None
    if kod != 0 or not isinstance(svar, dict):
        orsak = 'flödesprovet blev inte klart i tid' if kod == 'tid' else f'flödesprovet gav inget svar (kod {kod})'
        return {'flode': nej, 'flode_orsak': {i: orsak for i in nej}}
    gick = {i: svar.get('flode', {}).get(i) is True for i in nej}
    orsak = {i: str(svar.get('flode_orsak', {}).get(i) or 'okänd orsak')[:160] for i in nej if not gick[i]}
    return {'flode': gick, 'flode_orsak': orsak}


def _barn(python, indata, grans):
    """Kör flödena i en egen processgrupp; dödar hela gruppen vid tidsgränsen."""
    p = subprocess.Popen([python, '-I', str(Path(__file__).resolve()), '--barn'], stdin=subprocess.PIPE,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True,
                         env={'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': '/tmp'})
    try:
        ut, _ = p.communicate(indata.encode('utf-8'), timeout=grans)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except OSError:
            pass
        p.wait()
        return 'tid', ''
    return p.returncode, ut.decode('utf-8', 'replace')


# ---------------------------------------------------------------- barnprocessen
# starta, klickmal och falt används också av provarloopen (cloud/provare.py), så att båda hittar samma saker på sidan.
def starta(pw, binar):
    return pw.chromium.launch(executable_path=binar, headless=True, chromium_sandbox=True,
                              args=['--disable-gpu', '--no-first-run', '--no-default-browser-check',
                                    '--disable-extensions'])


def klickmal(sida, mal):
    return sida.get_by_role('button', name=mal).or_(sida.get_by_role('link', name=mal)) \
        .or_(sida.get_by_text(mal, exact=True))


def falt(sida, mal):
    return sida.get_by_label(mal).or_(sida.get_by_placeholder(mal))


def _ett_flode(webblasare, bas, ua, flode):
    """-> (gick, orsak). Varje steg har STEG_MS; ett steg som lämnar värden underkänner flödet."""
    vard = urlsplit(bas).hostname
    kontext = None
    try:
        kontext = webblasare.new_context(user_agent=ua or None)
        sida = kontext.new_page()
        sida.set_default_timeout(STEG_MS)
        sida.goto(bas + '/', wait_until='load')
        for n, s in enumerate(flode['steg'], 1):
            try:
                if s['gor'] == 'ga_till':
                    sida.goto(bas + s['mal'], wait_until='load')
                elif s['gor'] == 'klicka':
                    klickmal(sida, s['mal']).first.click()
                elif s['gor'] == 'fyll_i':
                    falt(sida, s['mal']).first.fill(s['varde'])
                else:
                    sida.get_by_text(s['mal']).first.wait_for(state='visible')
            except Exception as exc:
                fel = 'hittades inte i tid' if type(exc).__name__ == 'TimeoutError' else type(exc).__name__
                return False, f'steg {n} ({beskriv(s)}): {fel}'
            if urlsplit(sida.url).hostname != vard:
                return False, f'steg {n} ({beskriv(s)}): lämnade {vard}'
        return True, None
    except Exception as exc:  # Startsidan öppnades inte.
        return False, f'sidan öppnades inte ({type(exc).__name__})'
    finally:
        if kontext is not None:
            kontext.close()


def barn(indata, *, playwright=None):
    if playwright is None:
        from playwright.sync_api import sync_playwright as playwright
    gick, orsak = {}, {}
    with playwright() as pw:
        webblasare = starta(pw, indata['binar'])
        try:
            for f in floden([{'typ': 'flode', **x} for x in indata.get('floden') or []]):
                ok, varfor = _ett_flode(webblasare, indata['bas'], indata.get('ua'), f)
                gick[f['id']] = ok
                if varfor:
                    orsak[f['id']] = varfor[:160]
        finally:
            webblasare.close()
    return {'flode': gick, 'flode_orsak': orsak}


if __name__ == '__main__' and sys.argv[1:] == ['--barn']:
    try:
        sys.stdout.buffer.write(json.dumps(barn(json.loads(sys.stdin.buffer.read().decode('utf-8')))).encode('utf-8') + b'\n')
    except Exception as exc:  # noqa: BLE001 - barnet svarar alltid med en rad
        sys.stdout.buffer.write(json.dumps({'fel': type(exc).__name__}).encode('utf-8') + b'\n')
        sys.exit(3)
