"""Publicerar Växeln (en Edge Function) från main, sparar föregående version och kan återställa.

Ägarens beställning 2026-11-29: "Du bygger" (publiceringsworkflow med dispatch som sparar
föregående version och kan återställa). AGARBESLUT 2026-11-23 kräver en mekanism för
publicering av Växeln innan mandatet gäller. Handpublicering genom ett verktygsanrop går
inte: de elva filerna är 216 kB och ryms inte i ett svar (två försök 2026-11-29 04:40).

Kontraktet är läst ur Supabase CLI:s källkod (github.com/supabase/cli, MIT, f57f691),
inte gissat:
- apps/cli/src/shared/functions/deploy.ts:1748 uploadFunctionSource
- packages/api/src/generated/contracts.ts:23246 v1DeployAFunction
  POST /v1/projects/{ref}/functions/deploy?slug=<slug>, multipart/form-data
- packages/api/src/internal/client.ts:465 asFormDataInput
  fältet metadata är ett vanligt textfält med JSON, fältet file upprepas en gång per fil
  och filnamnet är sökvägen relativt arbetskatalogen (supabase/functions/...)
- apps/cli/src/shared/functions/deploy.ts:1205 verify_jwt tas från den driftsatta funktionen
  när konfigurationen inte säger något; det här skriptet gör likadant och ändrar den aldrig
- apps/cli/src/shared/functions/download.ts:754 GET .../functions/{slug}/body med
  Accept: multipart/form-data ger källfilerna tillbaka

Ordningen i --publicera:
  1. läs den driftsatta funktionen (version, ezbr_sha256, verify_jwt, entrypoint_path)
  2. läs tillbaka den driftsatta källan och spara den till katalogen för föregående version
  3. räkna ut filuppsättningen ur importgrafen från main och visa sha256 per fil
  4. publicera
  5. läs av igen: versionen ska ha ökat, status ACTIVE, verify_jwt oförändrad
  6. läs tillbaka källan och jämför byte för byte med det som skickades
  7. skriv kvittot

Återställning: --publicera --fran-sha <commit>, där commiten är en förfader till den
utcheckade main. Då skickas filerna som de såg ut där i stället för i main. Varje körning
laddar dessutom upp den föregående driftsatta källan som artefakt med sha256 per fil i
kvittot, så att det går att pröva att commiten ger exakt de byten. Versionsnumret går
bara uppåt; innehållet går tillbaka.
"""
import argparse
import datetime as dt
import hashlib
import json
import os
import re
import secrets
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

API = 'https://api.supabase.com/v1/projects/'
ROT = Path(__file__).resolve().parents[1]
FUNKTIONSROT = 'supabase/functions'
# Växeln har ingen deno.json, så ingen importkarta skickas. static_patterns är tom.
IMPORT = re.compile(
    r'''(?:\bfrom\s*|\bimport\s*\(\s*|\bexport\s*\*\s*from\s*|^\s*import\s+)['"]([^'"\n]+)['"]''',
    re.M)
GRANS = 8 * 1024 * 1024


class Stopp(Exception):
    pass


class UtanOmdirigering(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def http(url, metod, token, data=None, content_type=None, accept='application/json'):
    """Ett anrop. Returnerar (kod, rubriker, kropp som bytes). Token skrivs aldrig ut."""
    rubriker = {'Accept': accept, 'Authorization': 'Bearer ' + token}
    if content_type:
        rubriker['Content-Type'] = content_type
    begaran = urllib.request.Request(url, method=metod, headers=rubriker, data=data)
    try:
        try:
            svar = urllib.request.build_opener(UtanOmdirigering()).open(begaran, timeout=120)
        except urllib.error.HTTPError as fel:
            svar = fel
        with svar:
            rad = svar.read(GRANS + 1)
            if len(rad) > GRANS:
                raise Stopp('svaret är större än ' + str(GRANS) + ' byte')
            return svar.code, dict(svar.headers), rad
    except Stopp:
        raise
    except Exception as fel:
        raise Stopp('anropet misslyckades: ' + type(fel).__name__) from None


def sha256(rad):
    return hashlib.sha256(rad).hexdigest()


def las_funktion(send, token, projekt, slug):
    kod, _, rad = send(API + projekt + '/functions/' + slug, 'GET', token)
    if kod != 200:
        raise Stopp('kunde inte läsa funktionen ' + slug + ': HTTP ' + str(kod))
    try:
        return json.loads(rad)
    except Exception:
        raise Stopp('svaret för ' + slug + ' är inte JSON') from None


def las_fran_arbetstrad(rot):
    def las(rel):
        fil = rot / rel
        return fil.read_bytes() if fil.is_file() else None
    return las


def las_fran_sha(sha, rot=ROT):
    """Läsare för en commit som är en förfader till main. Rör inte arbetsträdet."""
    if not re.fullmatch(r'[0-9a-f]{40}', sha):
        raise Stopp('återställningens commit måste vara 40 hexsiffror')
    git = ['git', '-C', str(rot)]
    if subprocess.run(git + ['merge-base', '--is-ancestor', sha, 'HEAD'],
                      capture_output=True).returncode != 0:
        raise Stopp('commiten ' + sha[:12] + ' är inte en förfader till den utcheckade main')

    def las(rel):
        kort = subprocess.run(git + ['show', sha + ':' + rel], capture_output=True)
        return kort.stdout if kort.returncode == 0 else None
    return las


def importgraf(las, ingang):
    """Filuppsättningen som ska skickas: ingången och allt den importerar, rekursivt.

    Samma uppsättning som deno info ger för supabase/functions/vaxel/index.ts (elva filer
    2026-11-29; prövat i tests/test_vaxel_publicera.py). Bara relativa specificerare följs;
    allt annat (https, npm, node, jsr) är inte källfiler i repot.
    """
    kvar = [ingang]
    sedda = {}
    while kvar:
        rel = kvar.pop()
        if rel in sedda:
            continue
        if not rel.startswith(FUNKTIONSROT + '/'):
            raise Stopp('filen ligger utanför ' + FUNKTIONSROT + ': ' + rel)
        rad = las(rel)
        if rad is None:
            raise Stopp('filen finns inte: ' + rel)
        sedda[rel] = rad
        bas = Path('/' + rel).parent
        for spec in IMPORT.findall(rad.decode('utf-8')):
            if not spec.startswith('./') and not spec.startswith('../'):
                continue
            # Sökvägen normaliseras mot repots rot (prefixet /), så en import med ../ som
            # går förbi roten landar utanför FUNKTIONSROT och stoppas av kontrollen ovan.
            kvar.append(os.path.normpath(str(bas / spec)).lstrip('/'))
    return [(rel, sedda[rel]) for rel in sorted(sedda)]


def multipart(metadata, filer):
    """multipart/form-data: ett textfält metadata med JSON, ett file-fält per fil."""
    grans = '----zeusvaxel' + secrets.token_hex(16)
    delar = []
    rad_metadata = json.dumps(metadata, sort_keys=True).encode()
    delar.append(b'--' + grans.encode() + b'\r\n'
                 b'Content-Disposition: form-data; name="metadata"\r\n\r\n'
                 + rad_metadata + b'\r\n')
    for namn, innehall in filer:
        if '"' in namn or '\\' in namn or '\r' in namn or '\n' in namn:
            raise Stopp('otillåtet filnamn: ' + namn)
        delar.append(b'--' + grans.encode() + b'\r\n'
                     + ('Content-Disposition: form-data; name="file"; filename="%s"\r\n'
                        % namn).encode()
                     + b'Content-Type: application/octet-stream\r\n\r\n'
                     + innehall + b'\r\n')
    delar.append(b'--' + grans.encode() + b'--\r\n')
    kropp = b''.join(delar)
    if grans.encode() in rad_metadata or any(grans.encode() in i for _, i in filer):
        raise Stopp('gränssträngen finns i innehållet')
    return kropp, 'multipart/form-data; boundary=' + grans


def dela_multipart(rubriker, kropp):
    """Delar upp ett multipart-svar i {filnamn: byte}. Höjer Stopp om formen är en annan."""
    ct = ''
    for namn, varde in rubriker.items():
        if namn.lower() == 'content-type':
            ct = varde
    trad = re.search(r'boundary="?([^";]+)"?', ct)
    if 'multipart/' not in ct.lower() or not trad:
        raise Stopp('svaret är inte multipart (Content-Type: ' + (ct or 'saknas') + ')')
    grans = ('--' + trad.group(1)).encode()
    ut = {}
    for del_ in kropp.split(grans):
        if b'\r\n\r\n' not in del_:
            continue
        huvud, innehall = del_.split(b'\r\n\r\n', 1)
        namn = re.search(rb'filename="([^"]*)"', huvud)
        if not namn:
            continue
        ut[namn.group(1).decode()] = innehall[:-2] if innehall.endswith(b'\r\n') else innehall
    if not ut:
        raise Stopp('multipart-svaret innehåller inga filer')
    return ut


def las_tillbaka(send, token, projekt, slug):
    kod, rubriker, rad = send(API + projekt + '/functions/' + slug + '/body', 'GET', token,
                              accept='multipart/form-data')
    if kod != 200:
        raise Stopp('kunde inte läsa källan för ' + slug + ': HTTP ' + str(kod))
    return dela_multipart(rubriker, rad)


def spara(katalog, filer):
    for namn, innehall in filer.items():
        if namn.startswith('/') or '..' in Path(namn).parts:
            raise Stopp('otillåten sökväg i svaret: ' + namn)
        mal = katalog / namn
        mal.parent.mkdir(parents=True, exist_ok=True)
        mal.write_bytes(innehall)


def sammanfatta(rader):
    väg = os.environ.get('GITHUB_STEP_SUMMARY')
    text = '\n'.join(rader) + '\n'
    print(text, end='')
    if väg:
        with open(väg, 'a', encoding='utf-8') as fil:
            fil.write(text + '\n')


def forbered(slug, rot=ROT, las=None):
    ingang = FUNKTIONSROT + '/' + slug + '/index.ts'
    filer = importgraf(las or las_fran_arbetstrad(rot), ingang)
    rader = ['## Växeln: vad som skulle publiceras', '',
             '| Fil | Byte | sha256 |', '|---|---|---|']
    for rel, rad in filer:
        rader.append('| `%s` | %d | `%s` |' % (rel, len(rad), sha256(rad)))
    rader += ['', 'Ingång: `%s`. Antal filer: **%d**. Ingen importkarta, inga statiska filer.'
              % (ingang, len(filer))]
    sammanfatta(rader)
    return filer


def publicera(slug, projekt, token, send=http, rot=ROT, fran_sha=None, spara_till=None,
              kvitto=None, nu=None, las=None):
    if not token:
        raise Stopp('SUPABASE_ACCESS_TOKEN saknas i miljön zeus-drift')
    ingang = FUNKTIONSROT + '/' + slug + '/index.ts'
    fore = las_funktion(send, token, projekt, slug)
    if fore.get('status') != 'ACTIVE':
        raise Stopp('funktionen står som ' + str(fore.get('status')) + ', inte ACTIVE')
    verify_jwt = fore.get('verify_jwt')
    if type(verify_jwt) is not bool:
        raise Stopp('verify_jwt går inte att läsa i drift; publicerar inte')

    # 2. Spara föregående version. Lyckas den inte är det ett stopp: utan sparad källa finns
    # ingen återställningsväg, och ingenting har ändrats ännu.
    sparad = las_tillbaka(send, token, projekt, slug)
    if spara_till:
        spara(Path(spara_till), sparad)

    # 3. Filuppsättningen.
    if fran_sha:
        filer = importgraf(las or las_fran_sha(fran_sha, rot), ingang)
        kalla = 'återställning till commit ' + fran_sha
    else:
        filer = importgraf(las or las_fran_arbetstrad(rot), ingang)
        kalla = 'main ' + os.environ.get('GITHUB_SHA', 'okänd')
    if not any(namn == ingang for namn, _ in filer):
        raise Stopp('ingången ' + ingang + ' finns inte i filuppsättningen')
    summor = {namn: sha256(innehall) for namn, innehall in filer}

    metadata = {'name': slug, 'verify_jwt': verify_jwt, 'entrypoint_path': ingang,
                'static_patterns': []}
    kropp, content_type = multipart(metadata, filer)

    # 4. Publicera.
    kod, _, rad = send(API + projekt + '/functions/deploy?slug=' + slug, 'POST', token,
                       data=kropp, content_type=content_type)
    if kod != 201:
        raise Stopp('publiceringen gav HTTP ' + str(kod) + ' (ingen ny version)')
    try:
        svar = json.loads(rad)
    except Exception:
        raise Stopp('publiceringen gav HTTP 201 men inte JSON') from None

    # 5. Läs av igen.
    efter = las_funktion(send, token, projekt, slug)
    fel = []
    if not (isinstance(efter.get('version'), int) and efter['version'] > fore['version']):
        fel.append('versionen gick inte upp: %r → %r' % (fore.get('version'), efter.get('version')))
    if efter.get('status') != 'ACTIVE':
        fel.append('status är ' + str(efter.get('status')))
    if efter.get('verify_jwt') != verify_jwt:
        fel.append('verify_jwt ändrades: %r → %r' % (verify_jwt, efter.get('verify_jwt')))
    if not str(efter.get('entrypoint_path', '')).endswith(ingang):
        fel.append('entrypoint_path är ' + str(efter.get('entrypoint_path')))

    # 6. Läs tillbaka och jämför byte för byte.
    ny = las_tillbaka(send, token, projekt, slug)
    if set(ny) != set(summor):
        fel.append('filuppsättningen i drift är en annan: bara i drift %s, bara i källan %s'
                   % (sorted(set(ny) - set(summor)), sorted(set(summor) - set(ny))))
    else:
        for namn, innehall in filer:
            if ny[namn] != innehall:
                fel.append('filen skiljer sig i drift: ' + namn)

    kvittot = {
        'verified_at': (nu or dt.datetime.now(dt.timezone.utc)).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'funktion': slug,
        'projekt': projekt,
        'kalla': kalla,
        'run_id': os.environ.get('GITHUB_RUN_ID', ''),
        'foregaende': {'version': fore.get('version'), 'ezbr_sha256': fore.get('ezbr_sha256'),
                       'verify_jwt': verify_jwt,
                       'filer': {namn: sha256(innehall) for namn, innehall in sparad.items()}},
        'ny': {'version': efter.get('version'), 'ezbr_sha256': efter.get('ezbr_sha256'),
               'status': efter.get('status'), 'verify_jwt': efter.get('verify_jwt'),
               'entrypoint_path': efter.get('entrypoint_path')},
        'filer': summor,
        'svar_version': svar.get('version'),
        'kontroller': {
            'foregaende_version_sparad': True,
            'version_upp': 'versionen gick inte upp' not in ' '.join(fel),
            'avlasning_byte_for_byte': not any('skiljer sig' in f or 'filuppsättningen' in f
                                               for f in fel),
            'fel': fel,
        },
        'utfall': 'klart' if not fel else 'stopp',
    }
    if kvitto:
        text = json.dumps(kvittot, ensure_ascii=False, indent=2) + '\n'
        # Kvittot skrivs i samma process som har nyckeln, så formen prövas innan den skrivs:
        # ingen hemlighet ur miljön får finnas i texten.
        for namn in ('SUPABASE_ACCESS_TOKEN', 'GITHUB_TOKEN'):
            varde = os.environ.get(namn, '')
            if len(varde) > 7 and varde in text:
                raise Stopp('kvittot innehåller ' + namn + '; skriver inte')
        Path(kvitto).write_text(text, encoding='utf-8')
    rader = ['## Växeln publicerad' if not fel else '## Växeln: STOPP efter publicering', '',
             '| Bevis | Värde |', '|---|---|',
             '| Källa | %s |' % kalla,
             '| Föregående version | %s (ezbr_sha256 `%s`) |'
             % (fore.get('version'), fore.get('ezbr_sha256')),
             '| Ny version | %s (ezbr_sha256 `%s`) |'
             % (efter.get('version'), efter.get('ezbr_sha256')),
             '| Filer | %d, avlästa byte för byte i drift |' % len(filer),
             '| verify_jwt | %s (oförändrad) |' % verify_jwt,
             '| Föregående källa sparad | %d filer |' % len(sparad)]
    if fel:
        rader += ['', '**Fel:**'] + ['- ' + f for f in fel]
        rader += ['', 'Återställ med samma workflow: indata `aterstall_sha` = commiten vars '
                  'Växeln-filer har sha256-summorna under `foregaende` i kvittot.']
    sammanfatta(rader)
    if fel:
        raise Stopp('; '.join(fel))
    return kvittot


def aterstall_ur_miljon(env=None):
    """Återställningens commit ur miljön. Tom sträng betyder publicera main."""
    return (env if env is not None else os.environ).get('ZEUS_VAXEL_ATERSTALL') or None


def main(argv=None):
    tolk = argparse.ArgumentParser()
    tolk.add_argument('--forbered', action='store_true')
    tolk.add_argument('--publicera', action='store_true')
    tolk.add_argument('--funktion', default='vaxel')
    # Återställningens commit läses ur miljön (ZEUS_VAXEL_ATERSTALL) så att workflowet inte
    # behöver bygga argumentlistan villkorligt i skalet. Tom sträng betyder publicera main.
    tolk.add_argument('--fran-sha', default=aterstall_ur_miljon(),
                      help='återställ: commit (förfader till main) att skicka i stället för main')
    tolk.add_argument('--spara', default=None, help='katalog att spara föregående version i')
    tolk.add_argument('--kvitto', default=None)
    arg = tolk.parse_args(argv)
    if not re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,47}', arg.funktion):
        print('STOPP: otillåtet funktionsnamn', file=sys.stderr)
        return 2
    try:
        if arg.forbered:
            forbered(arg.funktion)
        elif arg.publicera:
            publicera(arg.funktion, os.environ.get('SUPABASE_PROJECT_REF', ''),
                      os.environ.get('SUPABASE_ACCESS_TOKEN', ''),
                      fran_sha=arg.fran_sha, spara_till=arg.spara, kvitto=arg.kvitto)
        else:
            tolk.error('välj --forbered eller --publicera')
    except Stopp as fel:
        print('STOPP: ' + str(fel), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
