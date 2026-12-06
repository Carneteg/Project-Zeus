"""419: signalen att ett projektrepos main har ändrats efter att ett byggs uppdrag gick till felkön.

Tobias 2026-12-06: "bygg rättningen så felkön körs om automatiskt". Vattens uppdrag 6d28501b stoppades 2026-12-05 16:39 UTC
för att två förutsättningar saknades; de kom på main 17:10 UTC, men databasen fick aldrig veta det (zeus_kodhandelser har
bara Carneteg/Project-Zeus). Det här steget körs i timjobbet zeus-project-infrastructure.yml, efter provisioneringen:

  1. zeus_felko_repo_kandidater_419() ger uppdragen som kan köras om (databasen prövar felklass, plan, order, budget,
     nödstopp, nattfönster, tak och pågående körningar) med projektets repo <org>/<slug>.
  2. För varje repo läses standardgrenens head och commitens tid (committer.date) med en kortlivad läsnyckel från appen
     "Zeus byggare" (contents read, metadata read, bara det repot; aldrig Carneteg).
  3. zeus_felko_repo_signal_419(uppdrag, sha, tid) avgör: bara en commit efter felet kör uppdraget igen.

Ingen modell anropas, inget skrivs till GitHub. Finns 419 inte i drift (PGRST202) avslutas steget utan fel, och ett fel
för ett repo stoppar inte de andra. Nycklar skrivs aldrig ut.
"""
import json
import os
import re
from datetime import datetime, timezone
from urllib.parse import quote

from cloud import github_app
from cloud.preview_http import bounded_request

SHA = re.compile(r'^[0-9a-f]{40}$')
REPO = re.compile(r'^([A-Za-z0-9][A-Za-z0-9-]{0,38})/([a-z0-9][a-z0-9-]{1,28}[a-z0-9])$')
UUID = re.compile(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
HOST = 'zxxxmxrhvhxpvgqebqhb.supabase.co'
MAX_KANDIDATER = 20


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


def main_head(repo, token, request=bounded_request):
    """(sha, commit_at i ISO 8601) för standardgrenens head i repo, eller ValueError."""
    m = REPO.match(repo or '')
    if not m or m.group(1).lower() == 'carneteg':
        raise ValueError('repo')
    headers = {'Authorization': 'Bearer ' + token, 'User-Agent': 'Zeus-byggare',
               'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28'}
    status, raw = request('api.github.com', '/repos/' + repo, headers, 65536, method='GET')
    if status != 200:
        raise ValueError(f'repo {status}')
    gren = json.loads(raw).get('default_branch')
    if not isinstance(gren, str) or not re.fullmatch(r'[A-Za-z0-9._/-]{1,100}', gren):
        raise ValueError('gren')
    status, raw = request('api.github.com', '/repos/' + repo + '/commits/' + quote(gren, safe=''), headers,
                          2_000_000, method='GET')
    if status != 200:
        raise ValueError(f'commit {status}')
    data = json.loads(raw)
    sha = data.get('sha')
    tid = ((data.get('commit') or {}).get('committer') or {}).get('date')
    if not isinstance(sha, str) or not SHA.match(sha) or not isinstance(tid, str):
        raise ValueError('commit')
    at = datetime.fromisoformat(tid.replace('Z', '+00:00'))
    if at.tzinfo is None:
        raise ValueError('tid')
    return sha, at.astimezone(timezone.utc).isoformat()


def kor(rpc, token_for, head=main_head):
    """Prövar varje kandidat en gång. Returnerar en rad per kandidat (aldrig nycklar)."""
    try:
        kandidater = rpc('zeus_felko_repo_kandidater_419', {})
    except Saknas:
        return [{'felko419': 'saknas'}]
    if not isinstance(kandidater, list):
        raise ValueError('kandidater')
    ut = []
    for k in kandidater[:MAX_KANDIDATER]:
        if (not isinstance(k, dict) or not UUID.match(str(k.get('task', ''))) or not REPO.match(str(k.get('repo', '')))):
            ut.append({'felko419': 'ogiltig_kandidat'})
            continue
        try:
            org, slug = k['repo'].split('/')
            sha, at = head(k['repo'], token_for(org, slug))
            svar = rpc('zeus_felko_repo_signal_419', {'p_task': k['task'], 'p_sha': sha, 'p_commit_at': at})
            ut.append({'felko419': (svar or {}).get('utfall', 'okant'), 'task': k['task'], 'sha': sha[:12]})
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
