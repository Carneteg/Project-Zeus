"""K1. Läs byggda filer eller en publik webbplats. Skicka aldrig ett formulär."""
import argparse
from datetime import datetime, timezone
from decimal import Decimal
from functools import lru_cache
import hashlib
import json
import mimetypes
import os
import tempfile
from pathlib import Path
import re
import shutil
import sys
from urllib.parse import urlsplit, urljoin

ROT = Path(__file__).resolve().parents[1]
if str(ROT) not in sys.path:
    sys.path.insert(0, str(ROT))

from cloud.preview_http import bounded_browser_get
from cloud.publish_flow import PublicationPending

SIDOR = ('/', '/om', '/integritet', '/kontakt')
RUBRIKER = ('content-security-policy', 'referrer-policy', 'permissions-policy', 'x-content-type-options')
MAX = 2_000_000
SAKNAS = (0, b'', {})
# Datakällor vars villkor ber om en länk, per projekt: exakt adress som webbläsaren återger den -> källans namn i
# projektets datakallor.json. Listan ligger här och inte i projektets repo, eftersom byggaren själv skriver
# datakallor.json och annars kunde godkänna vilken extern länk som helst. Ny rad kräver granskad PR.
KALLANKAR = {'elpriskollen': {'https://www.elprisetjustnu.se/': 'Elpriset just nu.se'}}
# Textrader om pris, geografi, data eller ägande som ägaren har godkänt, per projekt: ämne -> radernas sha256.
LOFTESAMNEN = ('pengar', 'geografi', 'data', 'agande')
GODKANDA_LOFTEN = Path(__file__).resolve().parent / 'godkanda_loften.json'


def hamta(url):
    u = urlsplit(url)
    if u.scheme != 'https' or not re.fullmatch(r'[a-z0-9.-]+\.[a-z]{2,}', u.netloc):
        return SAKNAS
    if re.search(r'(?:^|\.)(invalid|localhost|test|example|internal|local|example\.com)$', u.netloc):
        return SAKNAS
    try:
        return bounded_browser_get(u.netloc, (u.path or '/') + ('?' + u.query if u.query else ''), {}, MAX)[:3]
    except (OSError, ValueError, PublicationPending):
        return SAKNAS


def byggd(rot):
    """Återge bara publicerbara statiska filer, utan att starta projektkod på värden."""
    rot = Path(rot).resolve(strict=True)
    def fil(namn):
        if namn != '.vercelignore' and not re.fullmatch(r'[A-Za-z0-9_-][A-Za-z0-9_./-]*', namn):
            return b''
        p = rot / namn
        if not p.is_file() or p.resolve() != p or '..' in p.parts or p.stat().st_size > MAX:
            return b''
        return p.read_bytes()
    konfig = json.loads(fil('vercel.json') or b'{}')
    regler = fil('.vercelignore').decode().splitlines()
    rubriker = {h['key'].lower(): h['value'] for rad in konfig.get('headers', [])
                if rad['source'] == '/(.*)' for h in rad['headers']}
    def las(url):
        namn = urlsplit(url).path[1:] or 'index.html'
        if konfig.get('cleanUrls') and '.' not in namn:
            namn += '.html'
        if '/*' in regler and '!/' + namn not in regler and not any(
                r.startswith('!/') and r.endswith('/') and namn.startswith(r[2:]) for r in regler):
            return SAKNAS
        innehall = fil(namn)
        typ = mimetypes.guess_type(namn)[0] or 'application/octet-stream'
        return (200, innehall, rubriker | {'content-type': typ + '; charset=utf-8'}) if innehall else SAKNAS
    return las


def datafel(text, punkter, kallor, nu):
    fel = set()
    for k in kallor:
        if not (k.get('kalla') and k.get('licens') and type(k.get('maxalder_timmar')) is int
                and k['maxalder_timmar'] > 0 and type(k.get('kallangivelse')) is bool):
            fel.add('källregister')
        if k.get('kallangivelse', True) and (k.get('kalla','') not in text or k.get('licens','') not in text):
            fel.add('källangivelse')
    # Även äldre sidor utan märkt mätserie måste stoppas.
    monster = r'(?<!\w)-?\d+(?:[.,]\d+)?\s*(?:cm|mm|°C|kWh|öre/kWh|kr/kWh|°|m/s)(?!\w)'
    rest = text
    for p in punkter:
        rad = p['text']
        rest = rest.replace(rad, '', 1)
        k = next((k for k in kallor if k.get('kalla') == p.get('kalla')), None)
        if not k or not p.get('kalla') or p['kalla'] not in rad:
            fel.add('källangivelse')
        for f in ('enhet','referens'):
            if not p.get(f,'').strip() or p[f] not in rad:
                fel.add(f)
        try:
            tid = datetime.fromisoformat(p['tid'])
            alder = (nu - tid).total_seconds()
            if (not k or p['tid'][:10] not in rad or alder < 0 or
                (alder > k['maxalder_timmar'] * 3600 and not re.search(
                    r'inaktuell|säsongsläge|\d+ (?:timmar|dagar) (?:gammal|sedan)', rad, re.I))):
                fel.add('datafärskhet')
        except (KeyError, ValueError, TypeError):
            fel.add('datafärskhet')
    if re.search(monster, rest, re.I) or re.search(r'\b(?:badprov|mätvärde|spotpris)\b.*?\d', rest, re.I | re.S):
        fel.update(('datafärskhet','referens','källangivelse'))
    return fel


# En ren prisrad: beloppet, "inkl. moms" och eventuellt "per månad", inget annat.
MANAD = r'(?:\s*/\s*(?:mån|månad)|\s+per\s+månad)'
MOMS = r',?\s+(?:inkl\.?|inklusive)\s+moms'
PRISRAD = re.compile(r'(?:pris:?\s+)?(\d{1,3}(?:[ \u00a0]\d{3})+|\d{1,7})(?:[.,](\d{2}))?\s*(?:kr|kronor|sek)'
                     rf'(?:{MANAD}{MOMS}|{MOMS}{MANAD}?)\.?', re.I)


def eget_pris(rad, priser):
    """Raden är bara priset inklusive moms och beloppet är exakt ett av projektets sparade erbjudanden. Tabellen sparar
    inte om priset gäller per månad, så det prövas inte här."""
    m = PRISRAD.fullmatch(rad.strip())
    return bool(m) and Decimal(re.sub(r'\s', '', m[1]) + '.' + (m[2] or '00')) in {Decimal(p) for p in priser}


def innehall(sida, krav, bas, las, kallor=()):
    fel = set()
    registrerade = {k.get('kalla') for k in kallor if isinstance(k.get('kalla'), str)}
    html, text = sida['html'], sida['text']
    if re.search(r'\.invalid\b|\{\{', html, re.I):
        fel.add('platshållare')
    if re.search('publicera\\s+inte', html, re.I) and not krav.get('publiceringsbeslut'):
        fel.add('spärrmarkering')
    if not sida['avsandare'] or sida['avsandare'] != krav.get('avsandare'):
        fel.add('avsändare')
    if sida['epost'] and not sida['integritet']:
        fel.add('integritetslänk')
    if not all(sida['meta']) or not sida['h1'] or sida['h1'].casefold() == krav.get('namn','').casefold():
        fel.add('metadata')
    if not sida['meta'][2].startswith(bas + '/') or not sida['meta'][5].startswith(bas + '/'):
        fel.add('canonical eller delningsbild')
    for nr in (3, 5):
        url = urljoin(bas, sida['meta'][nr])
        if not url.startswith(bas + '/') or las(url)[0] != 200 or not las(url)[2].get('content-type','').startswith('image/'):
            fel.add('favicon eller delningsbild')
    for adress, antal in sida['formular']:
        if (not adress or not urljoin(bas, adress).startswith('https://')
                or urljoin(bas, adress) not in krav.get('mottagare', []) or '.invalid' in adress
                or adress.startswith(('#','?')) or urljoin(bas, adress) == bas + '/'):
            fel.add('mottagare')
        if antal > 3:
            fel.add('obligatoriska fält')
    for lank in sida['lankar']:
        u = urlsplit(lank)
        if u.scheme != 'https':
            # Eget namn: en länk som inte är https (javascript:, http:, data:) stoppar alltid en del, medan
            # 'extern länk' (https utanför ägarens lista) prövas vid projektslutet (K1_SLUTFEL i cloud/projektpr.py).
            fel.add('osäker länk')
            continue
        if u.netloc in ('buy.stripe.com', 'checkout.stripe.com') or re.search(
                r'avregistrera|unsubscribe|checkout|betal', u.path, re.I):
            # Ett GET får inte avregistrera, inleda köp eller skapa en session. Undantag: exakt den betallänk som Zeus
            # eget verktyg har skapat och sparat för projektet (egna_erbjudanden, läst ur G0 av byggkedjan och projektslutet).
            # Den skapas under bygget och kan därför inte stå i ägarens lista i förväg.
            egen = u.netloc == 'buy.stripe.com' and lank in krav.get('egna_betallankar', [])
            if not egen and krav.get('lankar', {}).get(lank) != krav.get('avsandare'):
                fel.add('länkens ägare')
            continue
        if u.netloc == urlsplit(bas).netloc:
            continue
        if krav.get('kallankar', {}).get(lank) in registrerade and lank not in krav.get('lankar', {}):
            # Projektets datakälla: länken står i KALLANKAR och källan i sidans datakallor.json. Svarar den inte är det
            # 'extern länk' (prövas vid projektslutet), så att källans driftstopp inte stoppar en del.
            if las(lank)[0] != 200:
                fel.add('extern länk')
            continue
        if u.scheme != 'https' or lank not in krav.get('lankar', {}):
            fel.add('extern länk')
        elif krav['lankar'][lank] != krav.get('avsandare') or las(lank)[0] != 200:
            fel.add('länkens ägare eller svar')
    def godkand(amne, rad):
        # Prisraden för ett erbjudande som Zeus eget verktyg har sparat behöver inte stå i ägarens löfteslista.
        return rad in krav.get('loften', {}).get(amne, []) or (
            lofteskvitto(rad) in (krav.get('godkanda_loften') or {}).get(amne, [])) or (
            amne == 'pengar' and eget_pris(rad, krav.get('egna_priser', [])))
    for amne, monster in (('pengar',r'\b(?:gratis|kostnadsfri|sparar|tjänar|\d+\s*(?:kr|sek|kronor))\b'),
                           ('geografi',r'\b(?:hela Sverige|rikstäckande|i hela landet|världen över)\b'),
                           ('data',r'\b(?:realtid|dagens|uppdateras varje|senaste mätning)\b'),
                           ('agande',r'\b(?:ägs av|drivs av|officiell tjänst)\b')):
        for rad in text.splitlines():
            if re.search(monster, rad, re.I) and not godkand(amne, rad.strip()):
                fel.add('strategi ' + amne)
    for amne, rad in sida['loften']:
        if not rad or not godkand(amne, rad):
            fel.add('strategi ' + amne)
    return fel


DOM = r"""() => {
 const alla = s => [...document.querySelectorAll(s)];
 const synlig = e => e.getClientRects().length && getComputedStyle(e).visibility !== 'hidden';
 const text = s => document.querySelector(s)?.innerText?.trim() || '';
 const mal = alla('a[href],button,input,textarea,select,summary,[role=button],[tabindex="0"]').filter(synlig);
 const rutor = mal.map(e=>e.getBoundingClientRect());
 const fel = [];
 if (document.documentElement.scrollWidth > innerWidth) fel.push('horisontell rullning');
 if (rutor.some(r=>r.width < 24 || r.height < 24)) fel.push('målytor');
 const ytor = [...new Set([...mal,...alla('h1,h2,h3,p,li,label,img').filter(synlig)])];
 if (ytor.length > 1000) throw Error('För många element');
 const box = ytor.map(e=>e.getBoundingClientRect());
 if (box.some((a,i)=>box.some((b,j)=>j>i && !ytor[i].contains(ytor[j]) && !ytor[j].contains(ytor[i]) &&
     Math.min(a.right,b.right)-Math.max(a.left,b.left)>1 &&
     Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top)>1))) fel.push('överlapp');
 // K1 kräver 4,5 även för stora siffror där axe godtar 3.
 const rgb = color => color.match(/[0-9.]+/g)?.map(Number);
 const ljus = c => c.slice(0,3).map(v=>v/255).map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4)
     .reduce((sum,v,i)=>sum+v*[.2126,.7152,.0722][i],0);
 for (const e of alla('body *').filter(synlig)) {
   if (![...e.childNodes].some(n=>n.nodeType===3 && n.textContent.trim())) continue;
   const f = rgb(getComputedStyle(e).color);
   let b, p=e;
   while(p) {
     const stil=getComputedStyle(p);
     if (stil.backgroundImage!=='none') break;
     b=rgb(stil.backgroundColor);
     if (b && b[3]!==0) break;
     p=p.parentElement;
   }
   if (!p) b=[255,255,255];
   if (f?.length===3 && b?.length===3) {
     const x=ljus(f)+.05, y=ljus(b)+.05;
     if (Math.max(x/y,y/x)<4.5) fel.push('kontrast');
   }
 }
 const meta = ['title','meta[name=description]','link[rel=canonical]','link[rel~=icon]',
     ...['title','image','description','url','type'].map(k=>'meta[property="og:'+k+'"]')].map(s=>{
     const e = document.querySelector(s);
     return (e?.getAttribute('content') || e?.getAttribute('href') || e?.textContent || '').trim();
 });
 return {fel,meta,html:document.documentElement.outerHTML,text:document.body.innerText,
    avsandare:text('footer [data-avsandare]'),h1:text('h1'),
    handel:alla('[data-handel]').filter(synlig).map(e=>[e.dataset.handel,e.innerText.trim()]),
    epost:!!document.querySelector('input[type=email],input[autocomplete=email]'),
    integritet:alla('a[href]').some(e=>synlig(e) && e.origin===location.origin && e.pathname==='/integritet'),
    formular:alla('form').map(e=>[e.getAttribute('action'),e.querySelectorAll(':required').length]),
    lankar:alla('a[href]').map(e=>e.href),
    punkter:alla('[data-matpunkt]').filter(synlig).map(e=>({...e.dataset,text:e.innerText})),
    loften:alla('[data-lofte]').filter(synlig).map(e=>[e.dataset.lofte,e.innerText.trim()])};
}"""

AXE = """async () => (await axe.run(document,{runOnly:{type:'tag',values:[
 'wcag2a','wcag2aa','wcag21a','wcag21aa','wcag22aa']}})).violations
 .filter(v=>['serious','critical'].includes(v.impact)).map(v=>v.id)"""


def granska(bas, krav, katalog, *, rot=None, get=hamta):
    katalog = Path(katalog)
    katalog.mkdir(parents=True, exist_ok=True)
    bas = bas.rstrip('/')
    if not re.fullmatch(r'https://[a-z0-9.-]+', bas):
        raise ValueError('Ogiltig basadress')

    def stopp(orsak):
        resultat = dict(godkand=False, fel=[orsak], varningar=[], bilder={},
                        adress=bas, byggd=bool(rot), tid=datetime.now(timezone.utc).isoformat())
        (katalog/'kvitto.json').write_text(json.dumps(resultat, ensure_ascii=False, indent=2))
        return resultat

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        return stopp('Playwright kunde inte importeras')

    lokal = byggd(rot) if rot else None
    @lru_cache(maxsize=128)
    def las(url):
        if lokal and url.startswith(bas + '/'):
            return lokal(url)
        return get(url)
    fel, varningar, bilder = set(), set(), {}
    if not rot and las(bas+'/')[0] == 0:
        return stopp('nätåtkomst saknas')
    if krav.get('artikel9') and not krav.get('dpia_beslut'):
        fel.add('DPIA')
    if krav.get('position') and not krav.get('s11_beslut'):
        fel.add('S11')
    if krav.get('projektklass') not in ('prov','intakt') or krav.get('skugglage'):
        fel.add('projektklass eller skuggläge')
    for fil in ('robots.txt','sitemap.xml','datakallor.json'):
        kod, kropp, _ = las(bas+'/'+fil)
        if fil == 'sitemap.xml' and (b'<urlset' not in kropp or any(
                ('<loc>' + bas + stig + '</loc>').encode() not in kropp for stig in SIDOR)):
            fel.add(fil)
        if fil == 'robots.txt' and b'user-agent:' not in kropp.lower():
            fel.add(fil)
        if kod != 200 or not kropp.strip() or b'<html' in kropp.lower():
            fel.add(fil)
    try:
        kallor = json.loads(las(bas+'/datakallor.json')[1])['kallor']
        if not isinstance(kallor,list) or not all(isinstance(k,dict) for k in kallor):
            raise ValueError
    except (ValueError,TypeError,KeyError):
        fel.add('källregister')
        kallor = []
    if las(bas+'/zeus-k1-saknas-404')[0] != 404 and not rot:
        fel.add('404-prov')
    antal = 0
    def svar(route):
        nonlocal antal
        antal += 1
        req = route.request
        if (antal > 300 or req.method != 'GET' or re.search(
                r'avregistrera|unsubscribe|checkout|betal|/logout|/delete', urlsplit(req.url).path, re.I) or not req.url.startswith(bas + '/') or
                req.resource_type not in ('document','script','stylesheet','image','font','fetch','xhr')):
            return route.abort()
        kod, kropp, headers = las(req.url)
        if req.resource_type in ('stylesheet','script') and kod != 200:
            fel.add('resurs saknas')
        if kod == 0:
            return route.fulfill(status=404, body='')
        route.fulfill(status=kod, headers=headers, body=kropp)
    komponenter = {}
    sidfel = {}  # K1 del 2: sidbundna fel per sida, så att en jämförelse före/efter ser vilken sida felet gäller
    sidtexter = set()
    with sync_playwright() as motor:
        browser = motor.chromium.launch(executable_path=shutil.which('chromium') or shutil.which('google-chrome'),env={'LANG':'sv_SE.UTF-8'})
        ctx = browser.new_context(service_workers='block', offline=True, bypass_csp=False)
        ctx.route('**/*', svar)
        ctx.route_web_socket('**/*', lambda ws: ws.close())
        sida = ctx.new_page()
        sida.set_default_timeout(10000)
        for stig in SIDOR:
            kod, kropp, huvuden = las(bas+stig)
            if kod != 200 or not kropp.strip():
                fel.add('standardsida '+stig if stig != '/' else 'startsida')
                continue
            if (not all(huvuden.get(h,'').strip() for h in RUBRIKER)
                    or "frame-ancestors 'none'" not in huvuden.get(RUBRIKER[0],'')
                    or huvuden.get('x-content-type-options') != 'nosniff'):
                fel.add('säkerhetsheaders')
                sidfel.setdefault(stig, set()).add('säkerhetsheaders')
            for bredd in (390,1440):
                sida.set_viewport_size({'width':bredd,'height':900})
                sida.goto(bas+stig, wait_until='networkidle')
                rad = sida.evaluate(DOM)
                if not rad['text'].strip() or re.search(r'\b(?:404|not found|sidan saknas)\b', rad['h1'], re.I):
                    fel.add('innehåll ' + stig)
                if re.search(rb'\.invalid\b|\{\{', kropp, re.I):
                    fel.add('platshållare')
                if re.search(rb'publicera\s+inte', kropp, re.I) and not krav.get('publiceringsbeslut'):
                    fel.add('spärrmarkering')
                fel.update(rad['fel'])
                sidans = innehall(rad, krav, bas, las, kallor)
                fel.update(sidans)
                sidfel.setdefault(stig, set()).update(sidans)
                register = kallor if stig == '/' or rad['punkter'] else []
                fel.update(datafel(rad['text'], rad['punkter'], register, datetime.now(timezone.utc)))
                if bredd == 390:
                    sidtexter.add(rad['text'])
                for typ, text in rad['handel']:
                    komponenter.setdefault((typ, bredd), []).append(text)
                namn = (stig[1:] or 'index') + '-' + str(bredd) + '.png'
                bild = sida.screenshot(path=katalog/namn, full_page=True, animations='disabled')
                bilder[namn] = hashlib.sha256(bild).hexdigest()
                sida.evaluate((ROT/'vendor/axe/axe.min.js').read_text())
                fel.update('axe '+kod for kod in sida.evaluate(AXE))
        browser.close()
    if len(sidtexter) != len(SIDOR):
        fel.add('standardsidor')
    handel = fel if krav.get('projektklass') == 'intakt' else varningar
    for kravnamn, uttryck in [('erbjudande',r'\b(köp|beställ|erbjudande|prenumerera)\b'),
                              ('köpvillkor','köpvillkor'),('ångerrätt','ångerrätt'),
                              ('pris inklusive moms',r'\d+\s*(kr|sek)\s*inkl(?:\.|usive)?\s*moms')]:
        if kravnamn == 'erbjudande' and krav.get('utan_erbjudande'):
            continue
        if not all(any(re.search(uttryck, text, re.I) and not re.search(
                r'\b(?:inga?|ingen|inget|saknas|inte)\b', text, re.I)
                for text in komponenter.get((kravnamn, bredd), [])) for bredd in (390,1440)):
            handel.add(kravnamn)
    resultat = dict(godkand=not fel, fel=sorted(fel), varningar=sorted(varningar), bilder=bilder,
                    sidfel={stig: sorted(namn) for stig, namn in sidfel.items() if namn},
                     adress=bas, byggd=bool(rot), tid=datetime.now(timezone.utc).isoformat())
    (katalog/'kvitto.json').write_text(json.dumps(resultat, ensure_ascii=False, indent=2))
    return resultat


def strategi(slug):
    """Ägarens strategifil ligger utanför projektets skrivområde."""
    if not re.fullmatch('[a-z0-9-]+', slug):
        raise ValueError('Ogiltig tjänst')
    grund = {'avsandare': os.environ.get('ZEUS_AVSANDARE','').strip(), 'namn':slug}
    mapp = os.environ.get('ZEUS_STRATEGIER')
    if os.environ.get('ZEUS_STRATEGIER_JSON'):
        grund.update(json.loads(os.environ['ZEUS_STRATEGIER_JSON']).get(slug, {}))
    if mapp:
        grund.update(json.loads((Path(mapp)/(slug+'.json')).read_text()))
    return grund | {'kallankar': KALLANKAR.get(slug, {}), 'godkanda_loften': godkanda_loften(slug)}


def lofteskvitto(rad):
    return hashlib.sha256(rad.encode()).hexdigest()


def godkanda_loften(slug):
    """Rader som ägaren har godkänt genom att merga PR:en som lägger in dem. Repot är publikt, så filen bär bara
    radens sha256. Ändras ett enda tecken i raden på sidan gäller godkännandet inte längre."""
    amnen = json.loads(GODKANDA_LOFTEN.read_text(encoding='utf-8')).get(slug, {})
    if not isinstance(amnen, dict) or not all(
            amne in LOFTESAMNEN and isinstance(rader, list)
            and all(isinstance(x, str) and re.fullmatch('[0-9a-f]{64}', x) for x in rader) for amne, rader in amnen.items()):
        raise ValueError('scripts/godkanda_loften.json har en ogiltig post för ' + slug)
    return amnen


def egna_erbjudanden(klient, projekt):
    """Betallänkarna och priserna som Zeus verktyg har sparat för just det projektet (083). Raderna skapas bara av
    zeus_projekt_erbjudande_spara och ändras aldrig."""
    rader = klient.table('zeus_projekt_erbjudanden').select('betallank,pris_sek').eq(
        'project_id', projekt).execute().data or []
    return {'egna_betallankar': [rad['betallank'] for rad in rader],
            'egna_priser': [str(rad['pris_sek']) for rad in rader if rad.get('pris_sek') is not None]}


def kvittomapp():
    return Path(tempfile.mkdtemp(prefix='zeus-k1-', dir=os.environ.get('ZEUS_KVITTON')))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('url')
    parser.add_argument('strategi', type=Path)
    parser.add_argument('kvitto', type=Path)
    parser.add_argument('--byggd', type=Path)
    args = parser.parse_args()
    resultat = granska(args.url, json.loads(args.strategi.read_text()), args.kvitto, rot=args.byggd)
    print(json.dumps(resultat, ensure_ascii=False))
    sys.exit(int(not resultat['godkand']))
