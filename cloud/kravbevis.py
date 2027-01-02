"""Z019: bevis per orderrad till kvalitetskontrollen (415).

Granskaren, i en annan modellfamilj än byggaren, pekar för varje rad i orderns klart_nar ut den provfil i ändringen som
visar raden. Koden litar inte på svaret: filen ska höra till ändringen och köras grönt för sig i en engångskopia av den
granskade versionen, och den mergade versionen ska ha samma innehåll. Det som håller sparas som kvittots markör
zeus-bevis-k<n>, som 415 redan läser. Allt annat ger ingen markör, och då är raden fortfarande oprövad.

Bevisen stoppar eller godkänner aldrig en del: de körs efter mergen, aldrig i byggytan, och markörens text har ingen siffra,
eftersom 400 räknar en markör med siffra som ett värde på sidan. Ett fel här gör bara att de uteblir.

Gränsen: proven är byggarens kod. En byggare som med avsikt skriver kod som gör sitt eget prov grönt stoppas inte här, bara
av granskaren som läser diffen.
"""
import os
from pathlib import Path
import re
import stat
import tempfile
import time

from cloud import kravprov as kpm

MAX_RADER = 20      # 415 läser högst 20 rader, och kvittot rymmer högst 20 markörer
MAX_FILER = 8       # provfiler som körs
FIL_TID_S = 60
MAX_TID_S = 120     # installation och alla provfiler tillsammans
VARDE = 'Zeus körde provet som visar hela kravet: grönt på mergad version'  # utan siffror, se ovan
NYCKEL = re.compile(r'^zeus-bevis-', re.I)
PROVFIL = re.compile(r'(?:[A-Za-z0-9_][A-Za-z0-9._-]*/)*[A-Za-z0-9_][A-Za-z0-9._-]*\.(?:test|spec|krav)\.(?:js|mjs|cjs)')
TOPP = re.compile(r'^(not ok|ok) [0-9]+ - (.*)$', re.MULTILINE)

FALT = {'type': 'array', 'description': 'Ett svar per numrerad rad i Klart när.', 'items': {
    'type': 'object', 'properties': {
        'rad': {'type': 'integer'},
        'visat': {'type': 'boolean', 'description': 'Visar ett prov i ändringen hela raden?'},
        'prov': {'type': 'string', 'description': 'Provfilens sökväg i diffen, eller tom text.'}},
    'required': ['rad', 'visat', 'prov']}}

INSTRUKTION = (
    ' Svara också i krav_bevis för varje numrerad rad i Klart när: visar en provfil i diffen raden? visat är true bara '
    'när en enda provfil prövar hela raden och skulle bli röd om raden inte var uppfylld. Ange filens exakta sökväg i prov. '
    'visat är false när bara en del av raden prövas, när provet inte kan bli rött av felet, när raden kräver något som '
    'provet ersätter med en attrapp (en riktig databas, en annan enhet, en publicerad sida, en människas bedömning), eller '
    'när raden bara syns i diffen. Är du osäker är svaret false. Svaret påverkar inte godkand, kriterier eller fynd: ett '
    'saknat prov här är inget fel i leveransen.')


def rader(order):
    """Orderns klart_nar i samma ordning och med samma nummer som 415 (K1 är första raden)."""
    texter = order.get('klart_nar')
    return list(enumerate(texter[:MAX_RADER], 1)) if isinstance(texter, list) else []


def fraga(order):
    return '\n\n## Klart när, numrerat\n' + '\n'.join(f'{n}. {t}' for n, t in rader(order))


def provfil(path):
    return isinstance(path, str) and len(path) <= 200 and '..' not in path and PROVFIL.fullmatch(path) is not None


def tolka(svar, order, andrade):
    """{radnummer: provfil} ur granskarens svar. Bara rader i ordern och provfiler i ändringen. En rad med två svar
    räknas som obesvarad."""
    giltiga, ut, sedda = {n for n, _ in rader(order)}, {}, set()
    for b in svar if isinstance(svar, list) else []:
        if not isinstance(b, dict) or type(b.get('rad')) is not int or b['rad'] not in giltiga:
            continue
        n = b['rad']
        if n in sedda:
            ut.pop(n, None)
            continue
        sedda.add(n)
        if b.get('visat') is True and provfil(b.get('prov')) and b['prov'] in andrade:
            ut[n] = b['prov']
    return ut


def gron(path, code, out):
    """Som kravprov.gron (441) för en vanlig provfil: kod 0, minst ett eget test, inget rött, överhoppat eller avbrutet
    och exakt en summering. En fil utan test rapporteras av node som ett test med filens namn och räknas inte."""
    out = out or ''
    topp = TOPP.findall(out)
    tal = [m.findall(out) for m in (kpm.PASS, kpm.FAIL, kpm.CANCELLED, kpm.SKIPPED, kpm.TODO)]
    return (code == 0 and bool(topp) and all(s == 'ok' for s, _ in topp)
            and not any(n.strip() == path or n.strip().endswith('/' + Path(path).name) or n.strip() == Path(path).name
                        for _, n in topp)
            and all(len(t) == 1 for t in tal) and int(tal[0][0]) >= 1 and all(int(t[0]) == 0 for t in tal[1:]))


def _vanlig_fil(wt, path):
    """En vanlig fil inuti arbetskatalogen. En länk kan peka på en annan fil än den granskade."""
    try:
        p = Path(wt) / path
        return stat.S_ISREG(os.lstat(p).st_mode) and p.resolve() == Path(wt).resolve() / path
    except OSError:
        return False


def prova(wt, pekat, sandbox, oforandrad, kvar=lambda: MAX_TID_S):
    """De utpekade raderna vars provfil är grön. oforandrad() säger att kopian är exakt den granskade versionen; den
    prövas före och efter varje fil, eftersom proven är byggarens kod. kvar() är sekunderna som är kvar."""
    resultat = {}
    for path in sorted(set(pekat.values()))[:MAX_FILER]:
        tid = min(FIL_TID_S, int(kvar()))
        if tid < 1 or not _vanlig_fil(wt, path) or not oforandrad():
            continue
        code, out = sandbox(wt, ['node', '--test', '--test-reporter=tap', path], timeout=tid)
        resultat[path] = gron(path, code, out) and oforandrad()
    return {n: p for n, p in pekat.items() if resultat.get(p) is True}


def bevisa(pekat, head, git, sandbox, install, tid_s=MAX_TID_S, now=time.monotonic):
    """Raderna med bevis, körda i en engångskopia av head. git(katalog, *args) är git mot byggets objekt med katalog som
    arbetskatalog. Kopian har bara det som är incheckat och det som låsfilen installerar."""
    slut = now() + min(MAX_TID_S, tid_s)
    if not pekat or tid_s < 1:
        return {}
    with tempfile.TemporaryDirectory(prefix='zeus-bevis-', ignore_cleanup_errors=True) as tmp:
        kopia = Path(tmp) / 'w'
        kopia.mkdir()
        git(kopia, 'checkout', '-q', '-f', '--detach', head)

        def oforandrad():
            rader = git(kopia, 'status', '--porcelain', '--untracked-files=all', '--ignored').splitlines()
            return git(kopia, 'rev-parse', 'HEAD').strip() == head and all(r.startswith(('!! node_modules/', '?? node_modules/')) for r in rader)
        if not oforandrad():
            return {}
        if _vanlig_fil(kopia, 'package-lock.json'):
            code, _ = sandbox(kopia, list(install), network=True, timeout=max(1, int(slut - now())))
            if code != 0:
                return {}
        return prova(kopia, pekat, sandbox, oforandrad, lambda: slut - now())


def samma_innehall(gh, head, mergad):
    """Mergen är en squash med egen sha. Bara samma träd betyder att det provade är det som publicerades."""
    trad = []
    for sha in (head, mergad):
        status, v = gh.call('GET', f'/git/commits/{sha}')
        t = v.get('tree') if status == 200 and isinstance(v, dict) else None
        trad.append(t.get('sha') if isinstance(t, dict) else None)
    return isinstance(trad[0], str) and len(trad[0]) == 40 and trad[0] == trad[1]


def markorer(sidans, bevis):
    """Kvittots markörer: sidans egna och bevisen. Sidan kan aldrig skriva zeus-bevis-…; de namnen tas alltid bort.
    Sidans markörer har företräde när platserna tar slut, eftersom 400 prövar krav mot dem."""
    ut = {k: v for k, v in (sidans if isinstance(sidans, dict) else {}).items() if not NYCKEL.match(str(k).strip())}
    for n in sorted(bevis or {}):
        if len(ut) < 20:
            ut[f'zeus-bevis-k{n}'] = VARDE
    return ut
