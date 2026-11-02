"""Skärmdumpar som bevis (migration 203, F69 i "Zeus kravspec – lärdomar från Hercules").

Före granskningen tas skärmdumpar av projektets webbplats före ändringen (produktionen, cellens webbadress) och efter
ändringen (PR:ens förhandsvisning på *.vercel.app), på desktop 1280×800 och mobil 375×812, i ljust och mörkt läge.
De sparas i den privata lagringen zeus-bevis under <projekt>/<order>/ och loggas i zeus_bevis som grindens bevis.
Saknas en adress, eller kan webbläsaren inte ta bilden, loggas det med orsaken. Bilderna tas av den förinstallerade
Chrome i körningen, med en tom miljö (inga nycklar) och bara mot https-adresser hos projektet eller Vercel.
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from urllib.parse import urlparse

ENHETER = {'desktop': (1280, 800), 'mobil': (375, 812)}
TEMAN = ('ljus', 'mork')
MOBIL_UA = ('Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) '
            'Version/18.0 Mobile/15E148 Safari/604.1')
TID_S = 60
MAX_BILD = 5 * 1024 * 1024
PNG = b'\x89PNG\r\n\x1a\n'


def chrome():
    for namn in ('google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser'):
        vag = shutil.which(namn)
        if vag:
            return vag
    return None


def tillaten(url, webbadress):
    """Bara https hos projektets egen webbadress eller en förhandsvisning på vercel.app."""
    try:
        u = urlparse(url or '')
    except ValueError:
        return False
    if u.scheme != 'https' or not u.hostname or u.username or u.password or len(url) > 500:
        return False
    egen = urlparse(webbadress).hostname if webbadress else None
    return u.hostname == egen or u.hostname.endswith('.vercel.app')


def ta(url, enhet, tema, *, run=subprocess.run, binar=None):
    """PNG-bytes eller None."""
    binar = binar or chrome()
    if not binar:
        return None
    w, h = ENHETER[enhet]
    with tempfile.TemporaryDirectory(prefix='zeus-bevis-') as tmp:
        ut = Path(tmp) / 'bild.png'
        args = [binar, '--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check',
                '--hide-scrollbars', '--disable-extensions', f'--user-data-dir={tmp}/profil',
                f'--window-size={w},{h}', f'--screenshot={ut}', '--virtual-time-budget=8000',
                '--blink-settings=preferredColorScheme=' + ('0' if tema == 'mork' else '1')]
        if tema == 'mork':
            args.append('--force-dark-mode')
        if enhet == 'mobil':
            args.append(f'--user-agent={MOBIL_UA}')
        args.append(url)
        try:
            run(args, capture_output=True, timeout=TID_S, env={'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': tmp})
        except (subprocess.TimeoutExpired, OSError):
            return None
        if not ut.is_file() or ut.stat().st_size > MAX_BILD:
            return None
        data = ut.read_bytes()
        return data if data.startswith(PNG) else None


def skarmdumpar(order, webbadress, forhandsvisning, ladda_upp, *, tagare=ta):
    """Tar bilderna och returnerar (rader till zeus_bevis_logga, kort text till granskaren)."""
    if not webbadress and not forhandsvisning:
        rad = {'slag': 'ingen_webbyta', 'orsak': 'Projektet har ingen webbadress och PR:en ingen förhandsvisning.'}
        return [rad], 'Skärmdumpar: inga (projektet har ingen webbyta ännu).'
    rader, tagna = [], []
    for fas, url in (('fore', webbadress), ('efter', forhandsvisning)):
        if not url or not tillaten(url, webbadress):
            orsak = ('Ingen förhandsvisning av PR:en hittades.' if fas == 'efter' else 'Projektet har ingen webbadress.') \
                if not url else 'Adressen är inte tillåten för skärmdumpar.'
            rader.append({'slag': 'saknas', 'fas': fas, 'orsak': orsak})
            continue
        for enhet in ENHETER:
            for tema in TEMAN:
                data = tagare(url, enhet, tema)
                if data is None:
                    rader.append({'slag': 'saknas', 'fas': fas, 'enhet': enhet, 'tema': tema, 'url': url,
                                  'orsak': 'Webbläsaren kunde inte ta bilden.'})
                    continue
                sokvag = f"{order['project_id']}/{order['order_id']}/{fas}-{enhet}-{tema}.png"
                try:
                    ladda_upp(sokvag, data)
                except Exception as e:  # noqa: BLE001  ett bevis som inte sparas loggas som saknat
                    rader.append({'slag': 'saknas', 'fas': fas, 'enhet': enhet, 'tema': tema, 'url': url,
                                  'orsak': f'Bilden kunde inte sparas ({type(e).__name__}).'})
                    continue
                rader.append({'slag': 'skarmdump', 'fas': fas, 'enhet': enhet, 'tema': tema, 'sokvag': sokvag, 'url': url})
                tagna.append(f'{fas} {enhet} {tema}')
    saknas = [r for r in rader if r['slag'] == 'saknas']
    text = (f"Skärmdumpar: {len(tagna)} av 8 sparade som bevis ({', '.join(tagna) or 'inga'})."
            + (' Saknas: ' + '; '.join(f"{r['fas']}{' ' + r['enhet'] + ' ' + r['tema'] if r.get('enhet') else ''}: {r['orsak']}"
                                       for r in saknas) if saknas else ''))
    return rader, text[:1500]
