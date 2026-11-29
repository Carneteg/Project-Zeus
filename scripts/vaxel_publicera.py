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
- apps/cli/src/shared/functions/download.ts:755 GET .../functions/{slug}/body med
  Accept: multipart/form-data ger källfilerna tillbaka
- apps/cli/src/shared/functions/download.ts:483 getPartPath: varje dels sökväg står i rubriken
  supabase-path, annars i filename. CLI:s egen fixtur (download.integration.test.ts:177) har
  filename="source/index.ts", alltså INTE uppladdningens sökväg. Därför görs den hårda
  kontrollen på innehållet (sha256 per del) och inte på namnen

Ordningen i --publicera:
  1. läs den driftsatta funktionen (version, ezbr_sha256, verify_jwt, entrypoint_path)
  2. läs tillbaka den driftsatta källan och spara den till katalogen för föregående version
  3. räkna ut filuppsättningen ur importgrafen från main och visa sha256 per fil
  4. publicera
  5. läs av igen: versionen ska ha ökat, status ACTIVE, verify_jwt oförändrad
  6. läs tillbaka källan och jämför byte för byte med det som skickades: samma antal delar
     och samma mängd sha256-summor. Namnen som kommer tillbaka skrivs i kvittot men styr
     ingen kontroll, eftersom servern inte lovar uppladdningens sökvägar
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
import posixpath
import re
import secrets
import subprocess
import sys
import tomllib
import urllib.error
import urllib.parse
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


class KvittoSkrivet(Exception):
    """Ett fel vars kvitto redan är skrivet, så att ingen skriver över det med ett magrare."""

    def __init__(self, fel):
        super().__init__(str(fel))
        self.fel = fel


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
        svar = json.loads(rad)
    except Exception:
        raise Stopp('svaret för ' + slug + ' är inte JSON') from None
    if not isinstance(svar, dict):
        raise Stopp('svaret för %s är inte ett objekt: %s' % (slug, type(svar).__name__))
    return svar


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
        # git show på en katalog ger returkod 0 och en trädlistning, så typen prövas först.
        typ = subprocess.run(git + ['cat-file', '-t', sha + ':' + rel], capture_output=True)
        if typ.returncode != 0 or typ.stdout.strip() != b'blob':
            return None
        kort = subprocess.run(git + ['cat-file', '-p', sha + ':' + rel], capture_output=True)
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
        try:
            text = rad.decode('utf-8')
        except UnicodeDecodeError:
            raise Stopp('filen är inte giltig UTF-8: ' + rel) from None
        for spec in IMPORT.findall(text):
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
    """Delar upp ett multipart-svar i [(namn, byte)]. Höjer Stopp om formen är en annan.

    Namnet tas ur rubriken supabase-path om den finns, annars ur filename, precis som
    getPartPath i CLI (download.ts:483). Delen metadata (inget av dem) hoppas över.
    """
    ct = ''
    for namn, varde in rubriker.items():
        if namn.lower() == 'content-type':
            ct = varde
    trad = re.search(r'boundary="?([^";]+)"?', ct)
    if 'multipart/' not in ct.lower() or not trad:
        raise Stopp('svaret är inte multipart (Content-Type: ' + (ct or 'saknas') + ')')
    grans = ('--' + trad.group(1)).encode()
    ut = []
    for del_ in kropp.split(grans):
        if b'\r\n\r\n' not in del_:
            continue
        huvud, innehall = del_.split(b'\r\n\r\n', 1)
        rad = innehall[:-2] if innehall.endswith(b'\r\n') else innehall
        namn = delens_namn(huvud)
        if namn:
            ut.append((namn, rad))
    if not ut:
        raise Stopp('multipart-svaret innehåller inga filer')
    return ut


def delens_namn(huvud):
    """Delens sökväg: supabase-path, annars filename* (RFC 5987), annars filename.

    Samma ordning som getPartPath och readContentDispositionFilename i CLI
    (download.ts:483 och :470). En del utan något av dem är metadata, inte en fil.
    """
    sokvag = re.search(rb'(?im)^supabase-path:[ \t]*([^\r\n]+)', huvud)
    if sokvag and sokvag.group(1).strip():
        return sokvag.group(1).strip().decode('utf-8', 'replace')
    rad = re.search(rb'(?im)^content-disposition:[ \t]*([^\r\n]*)', huvud)
    if not rad:
        return None
    disposition = rad.group(1)
    kodad = re.search(rb'(?i)(?:^|;)[ \t]*filename\*[ \t]*=([^;]*)', disposition)
    if kodad:
        varde = kodad.group(1).strip().strip(b'"').decode('utf-8', 'replace')
        # teckenuppsättning'språk'procentkodad text. Saknas de två apostroferna är värdet
        # trasigt, och då faller vi tillbaka på filename i stället för att hitta på ett namn.
        delar = varde.split("'", 2)
        # RFC 5987 tillåter bara dessa teckenuppsättningar. En okänd är ett trasigt värde,
        # och unquote skulle tiga om texten inte råkar innehålla någon procentkodning.
        if len(delar) == 3 and delar[0].lower() in ('', 'utf-8', 'iso-8859-1'):
            namn = urllib.parse.unquote(delar[2], encoding=delar[0] or 'utf-8',
                                        errors='replace')
            if namn:
                return namn
    vanligt = re.search(rb'(?i)(?:^|;)[ \t]*filename[ \t]*=[ \t]*"([^"]*)"', disposition)
    if vanligt and vanligt.group(1).strip():
        return vanligt.group(1).strip().decode('utf-8', 'replace')
    return None


def jamfor_avlasning(filer, ny):
    """(fel, hur) för avläsningen mot det som skickades.

    Servern namnger delarna själv, så sökvägarna kan vara andra. Är filnamnen entydiga på
    båda sidor paras varje fil för sig, så att innehållet binds till sin sökväg. Annars
    jämförs bara mängden sha256-summor, och kvittot säger att det var den svagare kontrollen.
    """
    if len(ny) != len(filer):
        return (['avläsningen stämmer inte: %d delar i drift mot %d skickade'
                 % (len(ny), len(filer))], 'antal delar')
    bas_skickat, bas_ny = {}, {}
    for karta, rader in ((bas_skickat, filer), (bas_ny, ny)):
        for namn, innehall in rader:
            karta.setdefault(posixpath.basename(namn), []).append((namn, innehall))
    entydiga = all(len(v) == 1 for v in bas_skickat.values()) and \
        all(len(v) == 1 for v in bas_ny.values())
    if entydiga and set(bas_ny) == set(bas_skickat):
        fel = []
        for bas, ((namn, innehall),) in sorted(bas_skickat.items()):
            (i_drift, rad) = bas_ny[bas][0]
            if rad != innehall:
                fel.append('filen skiljer sig i drift: %s (som %s)' % (namn, i_drift))
        return fel, 'per fil, parade på filnamn'
    skickade = sorted(sha256(innehall) for _, innehall in filer)
    i_drift = sorted(sha256(innehall) for _, innehall in ny)
    if skickade != i_drift:
        saknas = sorted(set(skickade) - set(i_drift))
        extra = sorted(set(i_drift) - set(skickade))
        return (['avläsningen stämmer inte: summor som saknas i drift %s, summor i drift som '
                 'inte skickades %s' % (saknas or 'inga', extra or 'inga')],
                'mängden sha256-summor')
    return [], 'mängden sha256-summor (filnamnen gick inte att para entydigt)'


def las_tillbaka(send, token, projekt, slug):
    kod, rubriker, rad = send(API + projekt + '/functions/' + slug + '/body', 'GET', token,
                              accept='multipart/form-data')
    if kod != 200:
        raise Stopp('kunde inte läsa källan för ' + slug + ': HTTP ' + str(kod))
    return dela_multipart(rubriker, rad)


def spara(katalog, filer):
    sedda = set()
    for namn, innehall in filer:
        if namn in sedda:
            raise Stopp('två delar i svaret har samma sökväg: ' + namn)
        sedda.add(namn)
        if (Path(namn).is_absolute() or '..' in Path(namn).parts or '\\' in namn
                or not namn or namn.startswith('/')):
            raise Stopp('otillåten sökväg i svaret: ' + namn)
        mal = katalog / namn
        mal.parent.mkdir(parents=True, exist_ok=True)
        mal.write_bytes(innehall)


STYRTECKEN = re.compile(r'[\x00-\x09\x0b-\x1f\x7f]')


def tryggt(varde, langd=200):
    """Ett värde ur svaret, gjort ofarligt för loggen och stegsammanfattningen.

    Servern bestämmer versioner, summor, status och felens inbakade värden. Texten går både till
    stdout i körningen och till GITHUB_STEP_SUMMARY, så kontrolltecken tas bort, radbrytningar blir
    mellanslag, "::" bryts (annars kan ett svar skriva en workflow-kommandorad, till exempel
    ::error:: eller ::stop-commands::) och "|" skrivs av så att tabellen inte går sönder.
    """
    text = STYRTECKEN.sub(' ', str(varde)).replace('\n', ' ')
    # "<" och "[" skrivs av: GITHUB_STEP_SUMMARY renderar markdown och en delmängd av HTML, så
    # både <img> och ![](...) hämtar en bild från en främmande värd när ägaren öppnar körningen.
    # Samma skäl som sites-admin/build.mjs har för att skriva "<" som <.
    text = (text.replace('::', ': :').replace('|', r'\|')
            .replace('<', '\\u003c').replace('[', r'\['))
    # Ett ensamt surrogat är giltig JSON men går inte att koda: print och skrivningen till
    # GITHUB_STEP_SUMMARY hade kastat UnicodeEncodeError. 'replace' gör det till ett frågetecken.
    text = text.encode('utf-8', 'replace').decode('utf-8')
    return text if len(text) <= langd else text[:langd] + '…'


def sammanfatta(rader):
    väg = os.environ.get('GITHUB_STEP_SUMMARY')
    text = STYRTECKEN.sub(' ', '\n'.join(rader)) + '\n'
    text = text.encode('utf-8', 'replace').decode('utf-8')
    print(text, end='')
    if not väg:
        return
    # Sammanfattningen är ett tillägg, aldrig ett villkor. Skrivfel får inte fälla steget efter en
    # lyckad publicering: då skulle den som anropar skriva ett nytt kvitto med utfall okant över det
    # kvitto som redan beskriver driften.
    try:
        with open(väg, 'a', encoding='utf-8') as fil:
            fil.write(text + '\n')
    except OSError as fel:
        print('kunde inte skriva GITHUB_STEP_SUMMARY: ' + type(fel).__name__, file=sys.stderr)


def kraver_importkarta(las, slug):
    """Stöds inte: metadata skickar tom importkarta och inga statiska filer, som CLI gör för en
    funktion utan importkarta. Hade funktionen en skulle den publiceras utan den.

    Sökvägarna är CLI:s: funktionens egen deno.json eller deno.jsonc, och den delade
    reservkartan supabase/functions/import_map.json (deploy.ts:2101 och :2169). Dessutom
    prövas nyckeln import_map under [functions.<slug>] i supabase/config.toml.
    """
    for rel in (FUNKTIONSROT + '/' + slug + '/deno.json',
                FUNKTIONSROT + '/' + slug + '/deno.jsonc',
                FUNKTIONSROT + '/import_map.json'):
        if las(rel) is not None:
            raise Stopp('funktionen har en importkarta (' + rel + '); det stöder skriptet inte')
    rad = las('supabase/config.toml')
    if rad is None:
        return
    # tomllib i stället för en regex: fyra giltiga TOML-former (citerad nyckel, blanksteg i
    # hakparentesen, inline-tabell och punktad nyckel) läses av CLI men fångas inte av en
    # regex. Går filen inte att tolka stoppar vi, eftersom vi då inte vet vad den säger.
    try:
        config = tomllib.loads(rad.decode('utf-8'))
    except (tomllib.TOMLDecodeError, UnicodeDecodeError) as fel:
        raise Stopp('supabase/config.toml går inte att tolka (%s); publicerar inte'
                    % type(fel).__name__) from None
    egen = (config.get('functions') or {}).get(slug) or {}
    if not isinstance(egen, dict):
        raise Stopp('supabase/config.toml har en oväntad form för functions.' + slug)
    # entrypoint flyttar funktionens ingång, och static_files skickas inte av skriptet
    # (metadata har alltid static_patterns: []), så båda skulle tappas tyst.
    for nyckel in ('import_map', 'entrypoint', 'static_files'):
        if egen.get(nyckel) not in (None, '', [], {}):
            raise Stopp('supabase/config.toml sätter %s för %s; det stöder skriptet inte'
                        % (nyckel, slug))


def forbered(slug, rot=ROT, las=None, fran_sha=None):
    ingang = FUNKTIONSROT + '/' + slug + '/index.ts'
    las = las or (las_fran_sha(fran_sha, rot) if fran_sha else las_fran_arbetstrad(rot))
    kraver_importkarta(las, slug)
    filer = importgraf(las, ingang)
    rader = ['## Växeln: vad som skulle publiceras', '',
             '| Fil | Byte | sha256 |', '|---|---|---|']
    for rel, rad in filer:
        rader.append('| `%s` | %d | `%s` |' % (rel, len(rad), sha256(rad)))
    rader += ['', 'Ingång: `%s`. Antal filer: **%d**. Ingen importkarta, inga statiska filer.'
              % (ingang, len(filer)),
              'Källa: %s.' % ('commit ' + fran_sha if fran_sha else 'arbetsträdet (main)')]
    sammanfatta(rader)
    return filer


def las_funktion_tyst(send, token, projekt, slug):
    """Läser funktionen men låter ett nytt fel passera, så att det första felet står kvar."""
    try:
        return las_funktion(send, token, projekt, slug)
    except Stopp:
        return {}


def grundkvitto(slug, projekt, kalla, fore, verify_jwt, sparad, summor, efter=None, fel=(),
                utfall='okant', nu=None, avlast=None, svar_version=None, hur=None):
    efter = efter or {}
    return {
        'verified_at': (nu or dt.datetime.now(dt.timezone.utc)).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'funktion': slug,
        'projekt': projekt,
        'kalla': kalla,
        'run_id': os.environ.get('GITHUB_RUN_ID', ''),
        'foregaende': {'version': fore.get('version'), 'ezbr_sha256': fore.get('ezbr_sha256'),
                       'verify_jwt': verify_jwt,
                       'filer': [{'namn_i_drift': namn, 'sha256': sha256(innehall)}
                                 for namn, innehall in sparad]},
        'ny': {'version': efter.get('version'), 'ezbr_sha256': efter.get('ezbr_sha256'),
               'status': efter.get('status'), 'verify_jwt': efter.get('verify_jwt'),
               'entrypoint_path': efter.get('entrypoint_path')},
        'filer': summor,
        'avlast_i_drift': [{'namn_i_drift': namn, 'sha256': summa}
                           for namn, summa in (avlast or [])],
        'svar_version': svar_version,
        'kontroller': {
            'foregaende_kalla_sparad': len(sparad),
            'version_upp': not any('versionen gick inte upp' in f for f in fel),
            # Bara den starka jämförelsen (parad per fil) räknas som byte för byte.
            'avlasning_byte_for_byte': avlast is not None and str(hur).startswith('per fil')
            and not any('avläsningen' in f or 'skiljer sig i drift' in f for f in fel),
            'avlasningen_jamfordes': hur,
            'fel': list(fel),
        },
        'utfall': utfall,
    }


def skriv_kvitto(vag, kvittot):
    if not vag:
        return
    text = json.dumps(kvittot, ensure_ascii=False, indent=2) + '\n'
    # Kvittot skrivs i samma process som har nyckeln, så formen prövas innan den skrivs:
    # ingen hemlighet ur miljön får finnas i texten.
    for namn in ('SUPABASE_ACCESS_TOKEN', 'GITHUB_TOKEN'):
        varde = os.environ.get(namn, '')
        if len(varde) > 7 and varde in text:
            # Felen bär värden ur svaret, så de går igenom tryggt() innan de hamnar i loggen.
            raise Stopp('kvittot innehåller %s och skrevs inte; felet som skulle skrivas var: %s'
                        % (namn, tryggt((kvittot.get('kontroller') or {}).get('fel'))))
    # Byte, inte write_text: ett svar kan bära ett ensamt surrogat (giltig JSON), och då kastar
    # kodningen UnicodeEncodeError mitt i skrivningen. Kvittot blev tomt, och felet kastades
    # igen inifrån hanteraren. 'replace' gör i stället tecknet till ett frågetecken.
    Path(vag).write_bytes(text.encode('utf-8', 'replace'))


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
    if not isinstance(fore.get('version'), int):
        raise Stopp('versionen går inte att läsa i drift (%r); publicerar inte'
                    % (fore.get('version'),))

    # 2. Spara föregående version. Lyckas den inte är det ett stopp: utan sparad källa finns
    # ingen återställningsväg, och ingenting har ändrats ännu.
    sparad = las_tillbaka(send, token, projekt, slug)
    if spara_till:
        spara(Path(spara_till), sparad)

    # 3. Filuppsättningen.
    if fran_sha:
        kallas_las = las or las_fran_sha(fran_sha, rot)
        kalla = 'återställning till commit ' + fran_sha
    else:
        kallas_las = las or las_fran_arbetstrad(rot)
        kalla = 'main ' + os.environ.get('GITHUB_SHA', 'okänd')
    kraver_importkarta(kallas_las, slug)
    filer = importgraf(kallas_las, ingang)
    if not any(namn == ingang for namn, _ in filer):
        raise Stopp('ingången ' + ingang + ' finns inte i filuppsättningen')
    summor = {namn: sha256(innehall) for namn, innehall in filer}

    # import_map_path skickas alltid, som CLI gör (deploy.ts:1204-1214), så att en tidigare
    # lagrad importkarta inte kan leva vidare för att fältet saknas.
    metadata = {'name': slug, 'verify_jwt': verify_jwt, 'entrypoint_path': ingang,
                'import_map_path': '', 'static_patterns': []}
    kropp, content_type = multipart(metadata, filer)

    # 4. Publicera. Ett tappat svar betyder inte att ingenting hände: då läses funktionen om,
    # och kvittot skrivs med utfallet okant så att läget aldrig är oskrivet.
    try:
        kod, _, rad = send(API + projekt + '/functions/deploy?slug=' + slug, 'POST', token,
                           data=kropp, content_type=content_type)
    except Stopp as fel:
        efter = las_funktion_tyst(send, token, projekt, slug)
        andrad = efter.get('version') != fore['version']
        skriv_kvitto(kvitto, grundkvitto(
            slug, projekt, kalla, fore, verify_jwt, sparad, summor,
            efter=efter, fel=[str(fel)], utfall='okant', nu=nu))
        raise Stopp('publiceringen svarade inte (%s); funktionen står nu på version %r '
                    '(före: %r) – %s' % (fel, efter.get('version'), fore['version'],
                                         'LÄGET ÄR ÄNDRAT, läs kvittot' if andrad
                                         else 'oförändrad')) from None
    if kod != 201:
        # En 502 eller 504 från något mellanled kan komma efter en lyckad publicering, så
        # läget läses om och skrivs i stället för att antas oförändrat.
        efter_oklart = las_funktion_tyst(send, token, projekt, slug)
        skriv_kvitto(kvitto, grundkvitto(
            slug, projekt, kalla, fore, verify_jwt, sparad, summor, efter=efter_oklart,
            fel=['publiceringen gav HTTP ' + str(kod)], utfall='okant', nu=nu))
        raise Stopp('publiceringen gav HTTP %s; funktionen står nu på version %r (före: %r)'
                    % (kod, efter_oklart.get('version'), fore['version']))
    # Härifrån är funktionen publicerad. Varje fel i avläsningen lämnar alltså driften
    # ändrad, så inget får ta ur funktionen utan att kvittot skrivs först.
    try:
        return efter_publicering(slug, projekt, token, send, ingang, kalla, fore, verify_jwt,
                                 sparad, summor, filer, rad, kvitto, nu)
    except KvittoSkrivet as inslaget:
        # Nytt fynd 2: steg 7 har redan skrivit ett rikare kvitto. Skriv inte över det.
        raise inslaget.fel from None
    except Exception as fel:
        # except Exception, inte except Stopp: ett oväntat undantag (t.ex. ett 201-svar som är
        # giltig JSON men inte ett objekt) får inte lämna driften ändrad utan kvitto.
        skriv_kvitto(kvitto, grundkvitto(
            slug, projekt, kalla, fore, verify_jwt, sparad, summor,
            efter=las_funktion_tyst(send, token, projekt, slug),
            fel=['%s: %s' % (type(fel).__name__, fel)], utfall='okant', nu=nu))
        raise


def efter_publicering(slug, projekt, token, send, ingang, kalla, fore, verify_jwt, sparad,
                      summor, filer, rad, kvitto, nu):
    """Steg 5 till 7, efter att publiceringen gett 201. Den som anropar skriver kvitto vid fel."""
    try:
        svar = json.loads(rad)
    except Exception:
        raise Stopp('publiceringen gav HTTP 201 men inte JSON') from None
    if not isinstance(svar, dict):
        raise Stopp('publiceringen gav HTTP 201 men svaret är inte ett objekt: %s'
                    % type(svar).__name__)

    # 5. Läs av igen. las_funktion kräver själv att svaret är ett objekt.
    efter = las_funktion(send, token, projekt, slug)
    fel = []
    if not (isinstance(efter.get('version'), int) and isinstance(fore.get('version'), int)
            and efter['version'] > fore['version']):
        fel.append('versionen gick inte upp: %r → %r' % (fore.get('version'), efter.get('version')))
    if efter.get('status') != 'ACTIVE':
        fel.append('status är ' + str(efter.get('status')))
    if efter.get('verify_jwt') != verify_jwt:
        fel.append('verify_jwt ändrades: %r → %r' % (verify_jwt, efter.get('verify_jwt')))
    # Servern lagrar entrypointen i sin egen form (CLI hanterar både en prefixad sökväg och
    # file:///src/index.ts, download.ts:545-564), så bara filnamnet jämförs. Varje funktions
    # ingång heter index.ts, så kontrollen fångar en tom eller helt annan sökväg – inte en
    # annan funktions ingång. Den grinden är i stället slug i URL:en och name i metadata.
    lagrad_ingang = str(efter.get('entrypoint_path') or '')
    if posixpath.basename(lagrad_ingang) != posixpath.basename(ingang):
        fel.append('entrypoint_path pekar inte på %s: %r'
                   % (posixpath.basename(ingang), lagrad_ingang))

    # 6. Läs tillbaka och jämför. Namnen som kommer tillbaka är serverns egna (supabase-path,
    # filename* eller filename, och CLI:s fixtur visar source/index.ts), så jamfor_avlasning
    # parar filerna på filnamn när det går och faller tillbaka på mängden summor annars.
    ny = las_tillbaka(send, token, projekt, slug)
    avlasningsfel, hur = jamfor_avlasning(filer, ny)
    fel += avlasningsfel

    kvittot = grundkvitto(slug, projekt, kalla, fore, verify_jwt, sparad, summor, efter=efter,
                          fel=fel, utfall='klart' if not fel else 'stopp', nu=nu,
                          avlast=[(namn, sha256(innehall)) for namn, innehall in ny],
                          svar_version=svar.get('version'), hur=hur)
    skriv_kvitto(kvitto, kvittot)
    # Allt härefter är invarianten: kvittot beskriver driften, och inget får skriva över det.
    # Utan den här inramningen fastnade varje undantag som inte är OSError i det breda except i
    # publicera(), som då skrev ett nytt kvitto med utfall okant över det riktiga.
    try:
        return sammanfatta_publiceringen(fel, kalla, fore, efter, filer, verify_jwt, sparad, hur,
                                         kvittot)
    except KvittoSkrivet:
        raise
    except Exception as annat:
        raise KvittoSkrivet(Stopp(
            'kvittot är skrivet, men steget efter publiceringen föll: %s%s'
            % (type(annat).__name__,
               ('; felen i kvittot: ' + '; '.join(tryggt(f) for f in fel)) if fel else ''))) from None


def sammanfatta_publiceringen(fel, kalla, fore, efter, filer, verify_jwt, sparad, hur, kvittot):
    rader = ['## Växeln publicerad' if not fel else '## Växeln: STOPP efter publicering', '',
             '| Bevis | Värde |', '|---|---|',
             '| Källa | %s |' % tryggt(kalla),
             '| Föregående version | %s (ezbr_sha256 `%s`) |'
             % (tryggt(fore.get('version')), tryggt(fore.get('ezbr_sha256'))),
             '| Ny version | %s (ezbr_sha256 `%s`) |'
             % (tryggt(efter.get('version')), tryggt(efter.get('ezbr_sha256'))),
             '| Filer | %d, avlästa i drift (%s) |' % (len(filer), tryggt(hur)),
             '| verify_jwt | %s (oförändrad) |' % tryggt(verify_jwt),
             '| Föregående källa sparad | %d filer |' % len(sparad)]
    if fel:
        rader += ['', '**Fel:**'] + ['- ' + tryggt(f) for f in fel]
        rader += ['', 'Återställ med samma workflow: indata `aterstall_sha` = commiten vars '
                  'Växeln-filer har sha256-summorna under `foregaende` i kvittot.']
    sammanfatta(rader)
    if fel:
        raise KvittoSkrivet(Stopp('; '.join(tryggt(f) for f in fel)))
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
            forbered(arg.funktion, fran_sha=arg.fran_sha)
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
