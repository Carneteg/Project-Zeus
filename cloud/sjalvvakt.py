"""211: självbyggets spärr för sökvägar (docs/plan/SJALVBYGGE.md).

När Zeus bygger i sin egen kod (Carneteg/Project-Zeus) får bara produktkod och dokumentation ändras. Samma
funktion prövar orderns sökvägar, varje fil som byggaren skriver eller tar bort, ändringarna före commit och den
slutliga diffen före push. Allt som styr Zeus själv nekas alltid, även om ordern skulle tillåta det:

  tillåtet   sites-admin/**, docs/**, cloud/**, tests/**
  nekat      .github/, .claude/, supabase/migrations/, scripts/agarbeslut*, självbyggets egna filer
             (den här filen, cloud/sjalvbygge.py, cloud/github_app.py, cloud/projektpr.py och
             självbyggets sandlåda), Zeus Scouts prov (tests/test_zeus_scout.py), .env-filer, nycklar, hemligheter och certifikat, requirements*.txt,
             .git och node_modules

Filen ändras aldrig av självbygget själv (den står i sin egen nekade lista).
"""
import fnmatch
from pathlib import Path, PurePosixPath
import sys

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud.projektbygge import ByggFel  # noqa: E402

TILLATNA = ('sites-admin/', 'docs/', 'cloud/', 'tests/')
NEKADE_MAPPAR = ('.github/', '.claude/', 'supabase/migrations/')
NEKADE_FILER = (
    'cloud/sjalvvakt.py',
    'cloud/sjalvbygge.py',
    'cloud/test_sjalvbygge.py',
    'cloud/github_app.py',
    'cloud/projektpr.py',
    'cloud/sandlada-sjalv.Dockerfile',
    # Zeus Scouts prov (scripts/zeus_scout.py ligger redan utanför de tillåtna mapparna).
    'tests/test_zeus_scout.py',
)
NEKADE_MONSTER = ('scripts/agarbeslut*',)
NEKADE_NAMN = ('.env', '.env.*', '*.env', '*.pem', '*.key', '*.p12', '*.pfx', '*.jks', '*.keystore', '*.crt',
               '*secret*', '*hemlig*', 'id_rsa*', 'id_ed25519*', 'id_ecdsa*', 'requirements*.txt', '.npmrc', '.netrc',
               '.pypirc')
NEKADE_DELAR = ('.git', 'node_modules')


class Nekad(ByggFel):
    """En sökväg som självbygget aldrig får ändra."""


def _normal(path):
    if not isinstance(path, str) or not path.strip() or '\x00' in path or '\\' in path or path.startswith('/'):
        return None
    p = path.strip().rstrip('/')
    parts = PurePosixPath(p).parts
    if not parts or any(x in ('..', '.', '') for x in parts):
        return None
    return '/'.join(parts)


def orsak(path):
    """None om självbygget får ändra filen, annars orsaken."""
    p = _normal(path)
    if p is None:
        return 'ogiltig sökväg'
    lag = p.lower()
    delar = lag.split('/')
    if any(d in NEKADE_DELAR for d in delar):
        return 'git och node_modules nekas'
    for m in NEKADE_MAPPAR:
        if lag == m.rstrip('/') or lag.startswith(m):
            return f'{m} ändras aldrig av självbygget'
    if lag in {f.lower() for f in NEKADE_FILER} or any(fnmatch.fnmatchcase(lag, m) for m in NEKADE_MONSTER):
        return 'självbyggets egna spärrar och verkställare ändras aldrig av självbygget'
    if any(fnmatch.fnmatchcase(d, m) for d in delar for m in NEKADE_NAMN):
        return 'nycklar, hemligheter, .env och beroendelåsning ändras aldrig av självbygget'
    if not any(p.startswith(r) for r in TILLATNA):
        return 'bara sites-admin/, docs/, cloud/ och tests/ får ändras'
    return None


def tillaten(path):
    return orsak(path) is None


def monster_ok(pattern):
    """Ett mönster i orderns sökvägar: inom de tillåtna mapparna och inte en nekad fil eller mapp."""
    if not isinstance(pattern, str) or not any(pattern.startswith(r) for r in TILLATNA):
        return False
    # Mönstret med jokertecknen ersatta (en mapp med en fil i) får inte peka på något nekat.
    prov = pattern + 'x' if pattern.endswith('/') else pattern
    for tecken in '*?[]':
        prov = prov.replace(tecken, 'x')
    return orsak(prov) is None


def provad(paths):
    """Kastar Nekad med de första orsakerna om någon av sökvägarna inte får ändras."""
    fel = []
    for p in paths:
        o = orsak(p)
        if o:
            fel.append(f'{p}: {o}')
    if fel:
        raise Nekad('självbygget nekar: ' + '; '.join(fel[:10]))
    return True
