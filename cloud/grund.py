"""Färdig databasgrund till projekt som ska spara data (Tobias 2026-12-28 "ja", mallar och provrättning).

Repot skapas från projektmallen innan projektets första plan finns (383), så mallen kan inte väljas efter planen.
Grunden läggs därför in när den första ordern som rör db/ byggs: Zeus skriver filerna i projektmallar/grund-databas/
före bygget, i samma PR. Byggaren skriver bara tabeller, funktioner och sidor.

Bara ett repo från Zeus egen mall utan egen databaskod får grunden. Annars byggs ordern som förut.
"""
import json
import re
from pathlib import Path

from cloud import projektbygge as pb

# Provet av .vercelignore i repon från före 2026-12-25 fäller package.json också med byggskript. Då följer dagens fil med.
IGNOREPROV = 'tests/vercelignore.js'
MALL = Path(__file__).resolve().parents[1] / 'projektmall'
KALLA = Path(__file__).resolve().parents[1] / 'projektmallar' / 'grund-databas'
MIGRATIONER = 'db/migrationer/'
NYCKELFIL = 'api/_db.js'
BYGGSKRIPT = 'node db/bygg.js'
# Utan snedstreck sist: med det ser Vercels bygge inte mappen och bygger inga funktioner (prövat med vercel build 2026-12-28).
API_UT = '!/api'
SLAPPS_UT = (API_UT, '!/db', '!/package.json', '!/package-lock.json')
REGION = 'arn1'  # Stockholm, som databasen
DATABASPAKET = {'pg', 'postgres', 'mysql2', 'mongodb', 'drizzle-orm', 'prisma', '@prisma/client', '@supabase/supabase-js',
                '@neondatabase/serverless', '@vercel/postgres', 'better-sqlite3'}

# Kräver ordern prov mot ett riktigt DOM-träd behövs ett paket, och paketlistan ligger utanför delens sökvägar.
DOMKALLA = Path(__file__).resolve().parents[1] / 'projektmallar' / 'dom-prov' / 'paket.json'
DOMKRAV = re.compile(r'\b[Rr]iktig(?:t|a)?\s+DOM\b|\bDOM-implementation|\bjsdom\b')
DOMPAKET = {'jsdom', 'happy-dom', 'linkedom', 'domino'}


# Finns någon av dem inte ger filer() None, och då ska planeraren inte räkna med grunden.
MALLFILER = {'ZEUS-PROJECT.json', 'index.html', 'package.json', 'package-lock.json', '.vercelignore'}


def ror_databas(sokvagar):
    """Sant när delen får skriva en migration där grunden läser dem."""
    return (pb.path_allowed(MIGRATIONER + '001_skapa.sql', sokvagar)
            or any(isinstance(v, str) and v.startswith(MIGRATIONER) for v in sokvagar))


def _json(wt, namn):
    p = Path(wt) / namn
    if p.is_symlink():
        raise ValueError(namn)
    varde = json.loads(p.read_text(encoding='utf-8'))
    if not isinstance(varde, dict):
        raise ValueError(namn)
    return varde


def _text(varde):
    return json.dumps(varde, ensure_ascii=False, indent=2) + '\n'


def slapp_ut(ignore, regler):
    """.vercelignore med reglerna tillagda, eller None när filen inte är mallens tillåtelselista."""
    rader = [r.rstrip('/') if r.rstrip('/') in regler else r for r in ignore.rstrip('\n').split('\n')]
    if '/*' not in rader:
        return None
    return '\n'.join(rader + [r for r in regler if r not in rader]) + '\n'


def bara_api(wt):
    """Den första ordern med funktioner men utan databas: mappen api/ måste släppas ut för att byggas."""
    wt = Path(wt)
    if not (wt / 'ZEUS-PROJECT.json').is_file() or (wt / 'api').exists():
        return None
    try:
        fore = (wt / '.vercelignore').read_text(encoding='utf-8')
    except (OSError, UnicodeError):
        return None
    efter = slapp_ut(fore, (API_UT,))
    return {'.vercelignore': efter} if efter and efter != fore else None


def filer(wt):
    """{sökväg: innehåll} som grunden skriver eller ändrar i repot. None när repot inte ska få grunden."""
    wt = Path(wt)
    kallor = {p.relative_to(KALLA).as_posix(): p.read_text(encoding='utf-8')
              for p in sorted(KALLA.rglob('*')) if p.is_file() and p.name != 'paket.json'}
    if not (wt / 'ZEUS-PROJECT.json').is_file() or not (wt / 'index.html').is_file() or (wt / 'db').exists() \
            or any((wt / f).exists() for f in kallor) or (wt / 'public').exists():
        return None
    try:
        paket, las = (_json(wt, f) for f in ('package.json', 'package-lock.json'))
        # Mallarna före 2026-12-15 saknar vercel.json.
        vercel = _json(wt, 'vercel.json') if (wt / 'vercel.json').exists() or (wt / 'vercel.json').is_symlink() else {}
        ignore = (wt / '.vercelignore').read_text(encoding='utf-8')
        gitignore = (wt / '.gitignore').read_text(encoding='utf-8') if (wt / '.gitignore').is_file() else ''
        nytt = json.loads((KALLA / 'paket.json').read_text(encoding='utf-8'))
        beroenden = {**paket.get('dependencies', {}), **paket.get('devDependencies', {})}
        skript, rot = dict(paket.get('scripts') or {}), las['packages']['']
        olika = [k for k, v in nytt['packages'].items() if las['packages'].get(k, v) != v]
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return None
    if (set(beroenden) & DATABASPAKET or skript.get('build') or olika or paket.get('type') != 'module'
            or {'buildCommand', 'outputDirectory', 'builds'} & set(vercel)
            or slapp_ut(ignore, SLAPPS_UT) is None):
        return None
    paket['scripts'] = {**skript, 'build': BYGGSKRIPT}
    paket['dependencies'] = dict(sorted({**paket.get('dependencies', {}), **nytt['dependencies']}.items()))
    rot['dependencies'] = paket['dependencies']
    las['packages'] = dict(sorted({**las['packages'], **nytt['packages']}.items()))
    vercel.setdefault('regions', [REGION])
    ut = {**kallor, 'package.json': _text(paket), 'package-lock.json': _text(las), 'vercel.json': _text(vercel),
          '.vercelignore': slapp_ut(ignore, SLAPPS_UT)}
    prov = wt / IGNOREPROV
    if prov.is_file() and 'paketFar' not in prov.read_text(encoding='utf-8', errors='replace'):
        ut[IGNOREPROV] = (MALL / IGNOREPROV).read_text(encoding='utf-8')
    if 'public/' not in gitignore.split('\n'):
        ut['.gitignore'] = gitignore + ('' if not gitignore or gitignore.endswith('\n') else '\n') + 'public/\n'
    return ut


def dom_filer(wt):
    """Paketlistan och låsfilen med jsdom för proven. None när repot inte är från Zeus mall eller redan har ett DOM-paket."""
    wt = Path(wt)
    if not (wt / 'ZEUS-PROJECT.json').is_file():
        return None
    try:
        paket, las = (_json(wt, f) for f in ('package.json', 'package-lock.json'))
        nytt = json.loads(DOMKALLA.read_text(encoding='utf-8'))
        rot = las['packages']['']
        if {**paket.get('dependencies', {}), **paket.get('devDependencies', {})}.keys() & DOMPAKET \
                or any(las['packages'].get(k, v) != v for k, v in nytt['packages'].items()):
            return None
        paket['devDependencies'] = dict(sorted({**paket.get('devDependencies', {}), **nytt['devDependencies']}.items()))
        rot['devDependencies'] = paket['devDependencies']
        las['packages'] = dict(sorted({**las['packages'], **nytt['packages']}.items()))
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return None
    return {'package.json': _text(paket), 'package-lock.json': _text(las)}


DOMTEXT = """## Riktigt DOM-träd i proven, redan inlagt av Zeus i den här ordern

- Ordern kräver prov mot ett riktigt DOM-träd. Zeus har lagt in `jsdom` som utvecklingspaket i `package.json` och
  `package-lock.json`. Ändra dem inte. Kör `install` innan du kör proven.
- Läs sidans egen HTML-fil: `import { JSDOM } from 'jsdom'`, sedan `new JSDOM(html, { url })`. Ge sidans skript
  `dom.window.document`. Klicka med `element.click()` och skicka formulär med en riktig händelse (`dispatchEvent`).
- Skriv ingen egen DOM-modell i de proven. jsdom räknar ingen layout: prova målytor mot stilmallen.
"""


ORDERTEXT = f"""## Databasgrund, redan skriven av Zeus i den här ordern

- Bygg vidare på den. Skriv ingen egen anslutning, ingen egen migreringskörning och inget eget byggskript.
- Tabeller: en ny numrerad fil per ändring i `{MIGRATIONER}` (`001_skapa.sql`, sedan `002_…`). Varje fil körs en gång i
  produktion vid bygget, i en egen transaktion. Skriv inte begin eller commit, och ändra aldrig en fil som redan är mergad.
- Varje ny tabell ska ha `alter table … enable row level security;`. Annars kan vem som helst läsa den.
- Funktioner i `api/`: `import {{ fraga, transaktion }} from './_db.js'`. Skicka värden som parametrar, aldrig i SQL-texten.
  `import {{ lasKropp }} from './_kropp.js'` läser och begränsar förfrågan. Fel från dem har `status` (400, 413 eller 503).
- `tests/databas.test.js` prövar grunden och dina SQL-filer. Kör `install` innan du kör prov som importerar `_db.js`.
- Vercel serverar bara `public/`, som `db/bygg.js` fyller. SQL, skript och paketlista hamnar aldrig på webben.
- Filerna som Zeus skrev: """


class Grund:
    """Grunden i en order. Filer utanför orderns sökvägar är Zeus: byggaren ändrar dem inte."""

    def __init__(self, wt, sokvagar, text=''):
        self.wt, self.sokvagar, self.text = Path(wt), sokvagar, text
        self.skrivna = {}
        self.dom = False

    def forbered(self):
        if ror_databas(self.sokvagar):
            nya = filer(self.wt)
        elif any(v.lstrip('/').startswith('api/') for v in self.sokvagar):
            nya = bara_api(self.wt)
        else:
            nya = None
        self.skrivna = dict(nya or {})
        self._spara(self.skrivna)
        # Efter databasgrunden, som också ändrar paketlistan.
        dom = dom_filer(self.wt) if DOMKRAV.search(self.text) else None
        if dom:
            self.dom = True
            self.skrivna.update(dom)
            self._spara(dom)
        return self if self.skrivna else None

    def _spara(self, vilka):
        for path in vilka:
            p = self.wt / path
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(self.skrivna[path], encoding='utf-8')

    def zeus_filer(self):
        """Filerna som byggaren inte får ändra. Resten hör till orderns sökvägar och får byggas vidare."""
        return {v: t for v, t in self.skrivna.items() if not pb.path_allowed(v, self.sokvagar)}

    def ororda(self):
        """Filerna som fortfarande är precis som Zeus skrev dem. De är ingen leverans från byggaren."""
        return {v for v, t in self.skrivna.items()
                if (self.wt / v).is_file() and (self.wt / v).read_text(encoding='utf-8', errors='replace') == t}

    def aterstall(self):
        """Efter bygget: Zeus egna filer som Zeus skrev dem (ett kommando i sandlådan kan ha ändrat dem)."""
        self._spara(self.zeus_filer())

    def ordertext(self):
        return '\n'.join(t for t in (self._grundtext(), DOMTEXT if self.dom else '') if t)

    def _grundtext(self):
        if NYCKELFIL not in self.skrivna:
            if '.vercelignore' not in self.skrivna:
                return ''
            return ('## Funktioner i api/\n\n- Zeus har släppt ut mappen `api` i `.vercelignore` i den här ordern, så att Vercel '
                    'bygger funktionerna.\n')
        return ORDERTEXT + ', '.join(f'`{f}`' for f in sorted(self.skrivna)) + '.\n'


def planeringstext(sokvagar):
    """Till planeraren, om ett repo från Zeus mall som ännu saknar databas."""
    if not MALLFILER <= set(sokvagar) or NYCKELFIL in sokvagar or any(v.startswith(('db/', 'public/')) for v in sokvagar):
        return ''
    return ('\n\nDATABAS: behöver produkten spara data på servern lägger Zeus själv in anslutningen, migreringskörningen, '
            'byggskriptet, paketlistan och .vercelignore i den första del vars sökvägar innehåller ' + MIGRATIONER + '. '
            'Ge den delen ' + MIGRATIONER + '001_skapa.sql och de api-filer som läser och skriver, och planera ingen egen '
            'del för grunden. Det gäller inte om package.json redan har ett byggskript eller ett databaspaket: då bygger delarna '
            'vidare på det som finns. Senare delar lägger sina tabelländringar i ' + MIGRATIONER + '002_… och framåt. Behövs ingen '
            'databas ska ingen sökväg börja med db/. Databasen är ett konto som ägaren kopplar: säg i motiveringen att den '
            'ska vara kopplad till projektet i Vercel innan delen publiceras.')
