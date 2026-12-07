"""419: kontrollen av ett blockerat byggs krav på projektrepots main, så att felkön körs om när hindret är borta.

Tobias 2026-12-06: "bygg rättningen så felkön körs om automatiskt", och efter granskningen på PR #1387: "Bygg om först".
Vattens uppdrag 6d28501b stoppades 2026-12-05 16:39 UTC för att två förutsättningar saknades; de kom på main 17:10 UTC,
men databasen fick aldrig veta det (zeus_kodhandelser har bara Carneteg/Project-Zeus).

En ny head är bara en anledning att kontrollera. Det blockerade försöket sparade sitt krav (cloud/projektpr.py,
zeus_felko_krav_spara_419): revisionen det läste och filerna som saknades där. Steget körs i timjobbet
zeus-project-infrastructure.yml, efter provisioneringen:

  1. zeus_felko_repo_kandidater_419() ger uppdragen med ett krav och utan hinder (databasen prövar felklass, plan, order,
     budget, nödstopp, nattfönster, tak och pågående körningar): projektets repo <org>/<slug>, den lästa revisionen och
     sökvägarna.
  2. main läses (som bygget gör, inte standardgrenen) med en kortlivad läsnyckel från appen "Zeus byggare" (contents
     read, metadata read, bara det repot; aldrig Carneteg). Är main den lästa revisionen har ingenting ändrats, och
     ingenting lämnas.
  3. Annars läses varje sökväg på main:s head med contents-API:t: filens blob-sha, eller null när den saknas.
  4. zeus_felko_repo_signal_419(uppdrag, läst sha, head, filer) avgör: bara när alla filer finns körs uppdraget om och
     räknas. Orelaterade commits (filerna saknas fortfarande) skriver ingenting och förbrukar inte taket.

Ingen modell anropas, inget skrivs till GitHub. Finns 419 inte i drift (PGRST202) avslutas steget utan fel, och ett fel
för ett repo stoppar inte de andra. Nycklar skrivs aldrig ut.
"""
import json
import os
import re
import time
from urllib.parse import quote

from cloud import github_app
from cloud.preview_http import bounded_request

SHA = re.compile(r'^[0-9a-f]{40}$')
REPO = re.compile(r'^([A-Za-z0-9][A-Za-z0-9-]{0,38})/([a-z0-9][a-z0-9-]{1,28}[a-z0-9])$')
UUID = re.compile(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
HOST = 'zxxxmxrhvhxpvgqebqhb.supabase.co'
MAX_KANDIDATER = 20
MAX_SOKVAGAR = 20
# Granskningen på PR #1387: steget delar jobbet med provisioneringen. Högst så många GitHub-anrop (nyckel, main och en
# per fil) och så många sekunder per körning; resten skjuts upp till nästa timme (raden 'uppskjuten').
MAX_GITHUB_ANROP = 120
TIDSBUDGET_S = 240


class Saknas(Exception):
    """419 finns inte i drift."""


def rpc_anrop(nyckel, request=bounded_request):
    """Ett anrop till exakt de två RPC:erna för 419, med servicenyckeln."""
    def rpc(namn, args):
        if namn not in ('zeus_felko_repo_kandidater_419', 'zeus_felko_repo_signal_419'):
            raise ValueError('rpc')
        headers = {'apikey': nyckel, 'Content-Type': 'application/json', 'Accept': 'application/json'}
        if not nyckel.startswith('sb_secret_'):
            headers['Authorization'] = 'Bearer ' + nyckel
        status, raw = request(HOST, '/rest/v1/rpc/' + namn, headers, 64000, method='POST',
                              body=json.dumps(args, ensure_ascii=True, separators=(',', ':')).encode())
        data = json.loads(raw or b'null')
        if status == 404 and isinstance(data, dict) and data.get('code') == 'PGRST202':
            raise Saknas(namn)
        if not 200 <= status < 300:
            raise RuntimeError(f'{namn} svarade {status}')
        return data
    return rpc


def giltig_sokvag(p):
    """Som databasens zeus_felko_sokvagar_419: relativ, 1–300 tecken, inget inledande :, utan \\, styrtecken,
    tomma delar, . eller .."""
    return (isinstance(p, str) and 1 <= len(p) <= 300 and not p.startswith(('/', ':'))
            and not re.search(r'[\\\x00-\x1f\x7f]', p) and all(d not in ('', '.', '..') for d in p.split('/')))


def _headers(token):
    return {'Authorization': 'Bearer ' + token, 'User-Agent': 'Zeus-byggare',
            'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28'}


def _repo(repo):
    m = REPO.match(repo or '')
    if not m or m.group(1).lower() == 'carneteg':
        raise ValueError('repo')
    return repo


def main_head(repo, token, request=bounded_request):
    """sha för main i repo, eller ValueError. Bygget läser alltid main i ett projektrepo (cloud/projektpr.py, bas_gren
    'main' utom för ett importerat repo, som aldrig är kandidat), så kontrollen läser samma gren och inte
    standardgrenen."""
    status, raw = request('api.github.com', '/repos/' + _repo(repo) + '/commits/main', _headers(token), 2_000_000,
                          method='GET')
    if status != 200:
        raise ValueError(f'commit {status}')
    sha = json.loads(raw).get('sha')
    if not isinstance(sha, str) or not SHA.match(sha):
        raise ValueError('commit')
    return sha


def fil_blob(repo, token, sha, sokvag, request=bounded_request):
    """Filens blob-sha på revisionen sha (contents-API:t), eller None när den saknas eller inte är en fil."""
    if not SHA.match(sha or '') or not giltig_sokvag(sokvag):
        raise ValueError('fil')
    status, raw = request('api.github.com', '/repos/' + _repo(repo) + '/contents/' + quote(sokvag, safe='/')
                          + '?ref=' + sha, _headers(token), 2_000_000, method='GET')
    if status == 404:
        return None
    if status != 200:
        raise ValueError(f'contents {status}')
    data = json.loads(raw)
    if not isinstance(data, dict) or data.get('type') != 'file' or data.get('path') != sokvag:
        return None  # en mapp (lista), en symlänk eller en undermodul är inte filen som saknades
    blob = data.get('sha')
    if not isinstance(blob, str) or not SHA.match(blob):
        raise ValueError('blob')
    return blob


def kor(rpc, token_for, head=main_head, blob=fil_blob, *, max_anrop=MAX_GITHUB_ANROP, tidsbudget_s=TIDSBUDGET_S,
        now=time.monotonic):
    """Kontrollerar varje kandidat en gång, inom max_anrop GitHub-anrop och tidsbudget_s sekunder. Returnerar en rad
    per kandidat (aldrig nycklar)."""
    start, anrop = now(), 0
    try:
        kandidater = rpc('zeus_felko_repo_kandidater_419', {})
    except Saknas:
        return [{'felko419': 'saknas'}]
    if not isinstance(kandidater, list):
        raise ValueError('kandidater')
    ut = []
    for k in kandidater[:MAX_KANDIDATER]:
        vagar = k.get('sokvagar') if isinstance(k, dict) else None
        if (not isinstance(k, dict) or not UUID.match(str(k.get('task', ''))) or not REPO.match(str(k.get('repo', '')))
                or not SHA.match(str(k.get('las_sha', ''))) or not isinstance(vagar, list)
                or not 1 <= len(vagar) <= MAX_SOKVAGAR or not all(giltig_sokvag(p) for p in vagar)):
            ut.append({'felko419': 'ogiltig_kandidat'})
            continue
        behov = 2 + len(vagar)  # nyckeln, main och en per fil
        if anrop + behov > max_anrop or now() - start > tidsbudget_s:
            ut.append({'felko419': 'uppskjuten', 'task': k['task']})
            continue
        anrop += behov
        try:
            org, slug = k['repo'].split('/')
            token = token_for(org, slug)
            sha = head(k['repo'], token)
            if sha == k['las_sha']:
                # Samma revision som det blockerade försöket läste: ingenting att kontrollera.
                ut.append({'felko419': 'oforandrad', 'task': k['task'], 'sha': sha[:12]})
                continue
            filer = [{'sokvag': p, 'blob': blob(k['repo'], token, sha, p)} for p in vagar]
            svar = rpc('zeus_felko_repo_signal_419', {'p_task': k['task'], 'p_las_sha': k['las_sha'],
                                                      'p_head_sha': sha, 'p_filer': filer})
            ut.append({'felko419': (svar or {}).get('utfall', 'okant'), 'task': k['task'], 'sha': sha[:12],
                       'saknas': sum(1 for f in filer if f['blob'] is None)})
        except Exception as e:  # noqa: BLE001  ett repo stoppar aldrig de andra
            ut.append({'felko419': 'fel', 'task': k['task'], 'fel': type(e).__name__})
    return ut


def main(env=None):
    env = os.environ if env is None else env
    nyckel = env.get('SUPABASE_SERVICE_ROLE_KEY', '')
    app_id, app_key = env.get('ZEUS_BYGGARE_APP_ID', ''), env.get('ZEUS_BYGGARE_APP_KEY', '')
    if not nyckel or not app_id or not app_key:
        print('{"felko419":"ingen_nyckel"}')
        return 0

    def token_for(org, slug):
        return github_app.installation_token(org, app_id, app_key, permissions=dict(github_app.BUILD_READ_PERMISSIONS),
                                             repositories=[slug])
    try:
        for rad in kor(rpc_anrop(nyckel), token_for):
            print(json.dumps(rad, ensure_ascii=True))
    except Exception as e:  # noqa: BLE001  steget får aldrig fälla provisioneringens jobb
        print(json.dumps({'felko419': 'fel', 'fel': type(e).__name__}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
