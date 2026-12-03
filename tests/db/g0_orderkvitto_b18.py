"""Kör B18:s ordinarie leveranskvitto mot avskilda Git-, Vercel- och webbläsarvägar."""

import hashlib
import json
import os
import subprocess
import tempfile
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

from playwright.sync_api import sync_playwright

from cloud import bevis, leveransprov, projektpr
from cloud.production_release import ProductionReleaseObserver
from tests.db.g0_orderkvitto_besok import receive_beacon
from tests.db.g0_orderkvitto_vatten import kundprov


SOKVAGAR = ('index.html', *kundprov.ASSETS)
DEPLOYMENT_ID = 'dpl_G0VattenB18'
DEPLOYMENT_HOST = 'fast-g0-vatten-b18.vercel.app'
ALIAS_UPDATED_AT = 1796100000000


class _ReadDatabase:
    def __init__(self, database, client):
        self.storage = database
        self.worker = client if isinstance(client, projektpr.Databas) else projektpr.Databas(client, None)

    def rpc(self, name, args):
        return self.worker.rpc(name, args)

    def installning(self, key):
        return self.worker.installning(key)

    def registrerat_vercelprojekt(self, project_id, slug):
        return self.storage.json('''select to_jsonb(vercel_projekt) from zeus_projektbyggen
where project_id=:'id'::uuid and slug=:'slug';''', service=True, id=project_id, slug=slug)


class _ReadGitHub:
    def __init__(self, github, client):
        self.repo = github
        self.worker = client

    def call(self, method, path):
        if method == 'GET' and path == '':
            return self.repo.dispatch(['repos', *self.repo.repo.split('/')], {}, 'GET', {}, {})
        return self.worker.call(method, path)


def _assets(github, sha, base):
    rules = github.git('show', f'{sha}:.vercelignore').decode().splitlines()
    assert '/*' in rules and set(l[1:] for l in rules if l.startswith('!')) == {'/' + p for p in SOKVAGAR}
    files = {}
    for path in SOKVAGAR:
        entry = github.git('ls-tree', sha, '--', path).split(b'\t', 1)
        assert len(entry) == 2 and entry[0].startswith(b'100644 blob ') and entry[1] == path.encode(), entry
        files[path] = subprocess.check_output(['git', '-C', str(github.directory), 'show', f'{sha}:{path}'], timeout=10)
        if path != 'index.html':
            assert github.git('rev-parse', f'{sha}:{path}') == github.git('rev-parse', f'{base}:{path}'), path
        else:
            assert files[path].strip() != github.git('show', f'{base}:{path}')
    return files


def publication_for(database, github, state, *, receive, ordinary_visit=True):
    assert isinstance(receive, bool) and isinstance(ordinary_visit, bool)

    def publication(order, db, gh, sha, *, sleep):
        assert state['product'] and state['path'] == 'index.html' and order['repo'] == github.repo
        assert order['_last_commit'] == state['base'] and sha == github.head() == state['adapter'].merge_sha
        files = _assets(github, sha, state['base'])
        content_hash = hashlib.sha256()
        for path, body in sorted(files.items()):
            content_hash.update(path.encode() + b'\0' + hashlib.sha256(body).digest())
        slug, project_id = order['slug'], order['project_id']
        alias_url = projektpr.produktionsadress(slug)
        alias = urlsplit(alias_url).netloc
        target = database.json('''select to_jsonb(m) from zeus_moln_deployment_mal m
where m.scope_key=:'id' and m.projekt_id=:'id'::uuid;''', id=project_id)
        assert target and target['root_directory'] is None
        team, project, repo_id = (target[k] for k in ('team_id', 'project_id', 'repo_id'))
        hit = []

        def vercel_get(host, path, headers, maximum):
            assert host == 'api.vercel.com' and headers['Authorization'] == 'Bearer synthetic-fixture-read'
            url = urlsplit(path)
            hit.append(url.path)
            query = parse_qs(url.query)
            assert query.get('teamId') == [team]
            if url.path == '/v4/aliases/' + alias:
                assert query.get('projectId') == [project]
                reply = {'alias': alias, 'uid': 'alias_G0VattenB18', 'projectId': project,
                         'updatedAt': ALIAS_UPDATED_AT, 'deploymentId': DEPLOYMENT_ID,
                         'deployment': {'id': DEPLOYMENT_ID, 'url': DEPLOYMENT_HOST}}
            elif url.path == '/v1/projects/' + project + '/rolling-release':
                reply = {'rollingRelease': None}
            elif url.path == '/v13/deployments/' + DEPLOYMENT_ID:
                assert query.get('withGitRepoInfo') == ['true']
                reply = {'id': DEPLOYMENT_ID, 'url': DEPLOYMENT_HOST, 'projectId': project,
                         'ownerId': team, 'target': 'production', 'readyState': 'READY',
                         'gitSource': {'type': 'github', 'repoId': repo_id, 'ref': 'main', 'sha': sha}}
            else:
                raise AssertionError(f'oväntat lokalt Vercel-anrop: {url.path}')
            response = json.dumps(reply).encode()
            assert len(response) <= maximum
            return 200, response

        captured, rejected, opened = [], [], []
        order_key = {'p_order': order['order_id']}
        read_db, read_gh = _ReadDatabase(database, db), _ReadGitHub(github, gh)
        visit_count = '''select to_jsonb(count(*)) from zeus_projekt_besok where project_id=:'id'::uuid;'''
        read_receipt = '''select to_jsonb(q) from zeus_projekt_leveranskvitton q where q.order_id=:'id'::uuid;'''
        before = database.json(visit_count, id=project_id)

        def route(request_route):
            request = request_route.request
            url = urlsplit(request.url)
            if request.method == 'GET' and url.scheme == 'https' and url.netloc in (alias, DEPLOYMENT_HOST):
                path = url.path.removeprefix('/') or 'index.html'
                if path in files:
                    mime = 'text/html; charset=utf-8' if path == 'index.html' else 'application/javascript'
                    request_route.fulfill(content_type=mime, body=files[path])
                    return
            if request.method == 'POST' and request.url == kundprov.BEACON:
                payload = json.loads(request.post_data)
                page_url = urlsplit(payload['url'])
                assert payload['projekt'] == slug and payload['typ'] == 'sidvisning' and payload['klick_id'] is None
                if page_url.netloc == DEPLOYMENT_HOST:
                    assert not page_url.query and payload['utm'] == {}
                    captured.append(('fast', 'spärrad före SQL'))
                elif payload['url'] == alias_url + '/':
                    assert ordinary_visit and payload['utm'] == {}
                    assert receive_beacon(database, request.post_data, request.headers['user-agent']) is True
                    captured.append(('omärkt alias', '091 sparad'))
                else:
                    assert page_url.netloc == alias and payload['url'] == opened[-1]
                    assert payload['utm'] == {key.removeprefix('utm_'): value[0]
                                              for key, value in parse_qs(page_url.query).items()}
                    assert payload['utm']['source'] == projektpr.LEVERANS_MARKOR
                    assert projektpr.KVITTO_NYCKEL.fullmatch(payload['utm']['content'])
                    assert receive_beacon(database, request.post_data, 'fixture-headless-browser') is False
                    assert database.json(visit_count, id=project_id) == before + int(ordinary_visit)
                    if receive:
                        assert receive_beacon(database, request.post_data, request.headers['user-agent']) is True
                    captured.append(('markerat alias', '091 sparad' if receive else 'spärrad före SQL'))
                request_route.fulfill(status=204, headers={'access-control-allow-origin': '*'})
                return
            rejected.append((request.method, url.netloc, url.path))
            request_route.abort()

        chromium = os.environ.get('ZEUS_WATER_CHROMIUM') or bevis.chrome()
        assert chromium
        with tempfile.TemporaryDirectory(prefix='zeus-b18-krom-') as home, sync_playwright() as pw:
            with pw.chromium.launch(executable_path=chromium, env={'PATH': os.defpath, 'HOME': home},
                                    args=['--host-resolver-rules=MAP * ~NOTFOUND', '--disable-quic']) as browser:
                context = browser.new_context(viewport={'width': 360, 'height': 850},
                                              user_agent=projektpr.WEBBLASARE_UA, service_workers='block')
                context.route('**/*', route)
                context.route_web_socket('**/*', lambda socket: socket.close())

                def observe(url, *, funktionskrav, deployment_url=None):
                    opened.append(url)
                    if deployment_url:
                        assert deployment_url == 'https://' + DEPLOYMENT_HOST and url == deployment_url + '/'
                    else:
                        assert url.startswith(alias_url + '/?') and not funktionskrav
                        if ordinary_visit:
                            # Samma projekt och öppna provfönster, men URL utan orderns markör.
                            other = context.new_page()
                            try:
                                response = other.goto(alias_url + '/', wait_until='networkidle')
                                assert response.ok and other.url == alias_url + '/'
                            finally:
                                other.close()
                    page = context.new_page()
                    try:
                        response = page.goto(url, wait_until='networkidle')
                        assert response.ok and page.url == url and not rejected
                        values = leveransprov.utslag_i_dom(page, funktionskrav)
                        if funktionskrav:
                            assert values == {key: state['adapter'].facts[key] for key in funktionskrav}, values
                        return {'gick': True, 'utslag': values}
                    finally:
                        page.close()

                with patch.dict(os.environ, {'VERCEL_READ_TOKEN': 'synthetic-fixture-read'}), patch.object(
                    projektpr, 'ProductionReleaseObserver', side_effect=lambda **opts: ProductionReleaseObserver(get=vercel_get, **opts)
                ):
                    result = projektpr.registrera_publicering(order, read_db, read_gh, sha, sleep=sleep, prov=observe,
                                                              vanta_s=0, besok_vanta_s=0)

        assert not rejected and len(opened) == 2
        assert hit == ['/v4/aliases/' + alias, '/v1/projects/' + project + '/rolling-release',
                       '/v13/deployments/' + DEPLOYMENT_ID, '/v1/projects/' + project + '/rolling-release',
                       '/v4/aliases/' + alias] * 2, hit
        expected = [('fast', 'spärrad före SQL')]
        if ordinary_visit:
            expected.append(('omärkt alias', '091 sparad'))
        expected.append(('markerat alias', '091 sparad' if receive else 'spärrad före SQL'))
        assert captured == expected, captured
        row = database.json(read_receipt, id=order['order_id'])
        proof = row['webblasarprov']['funktion']
        assert row['project_id'] == project_id and row['last_commit'] == state['base']
        assert row['head_sha'] == state['head'] and row['granskad_sha'] == state['head'] and row['mergad_sha'] == sha
        assert proof['version'] == 2 and proof['mergad_sha'] == sha
        assert proof['release']['deployment_id'] == DEPLOYMENT_ID and proof['release']['sha'] == sha
        assert proof['release']['alias_revision_source'] == 'updatedAt' and proof['release']['alias_updated_at'] == ALIAS_UPDATED_AT
        assert set(proof['utslag'].values()) == {True} and 'priser' not in row['webblasarprov']
        after = database.json(visit_count, id=project_id)
        assert after == before + int(ordinary_visit) + int(receive)
        unrelated = database.json("""
select coalesce(jsonb_agg(id),'[]') from zeus_projekt_besok
where project_id=:'id'::uuid and typ='sidvisning' and sokvag='/' and utm='{}'::jsonb
  and created_at between :'start'::timestamptz and clock_timestamp();
""", id=project_id, start=row['prov_start_at'])
        assert len(unrelated) == int(ordinary_visit) and row['besok_id'] not in unrelated, unrelated
        if receive:
            assert result['klar'] and row['status'] == 'klar' and row['saknas'] == []
            visit = database.json('''select to_jsonb(id) from zeus_projekt_besok
where id=:'visit'::bigint and project_id=:'project'::uuid and typ='sidvisning'
  and utm=jsonb_build_object('source', :'source', 'content', :'marker')
  and created_at >= :'start'::timestamptz;''', visit=row['besok_id'], project=project_id,
                source=projektpr.LEVERANS_MARKOR, marker=row['nyckel'], start=row['prov_start_at'])
            assert visit == row['besok_id'] and isinstance(visit, int)
        else:
            assert not result['klar'] and row['status'] == 'ofullstandig' and row['saknas'] == ['besoksrad']
            assert row['besok_id'] is None

        # Uppföljning räknar om samma kvitto. Ett klart kvitto ska också kunna återläsas via workern.
        retried = read_db.rpc('zeus_projekt_leveranskvitto_prova', order_key)
        assert (retried['status'], retried['saknas']) == (row['status'], row['saknas'])
        if receive:
            def no_new_proof(*args, **kwargs):
                raise AssertionError('Ett redan komplett B18-kvitto ska återläsas utan nytt produktprov.')

            repeated = projektpr.registrera_publicering(order, read_db, read_gh, sha, sleep=sleep, prov=no_new_proof,
                                                        release_observer=no_new_proof, vanta_s=0, besok_vanta_s=0)
            assert repeated['klar'] and repeated['kvitto']['nyckel'] == row['nyckel']
        after_replay = database.json(read_receipt, id=order['order_id'])
        stable_fields = ('status', 'saknas', 'nyckel', 'prov_start_at', 'besok_id', 'mergad_sha', 'webblasarprov')
        assert all(after_replay[field] == row[field] for field in stable_fields), (row, after_replay)
        assert database.json(visit_count, id=project_id) == after
        result['b18_prov'] = {'order_id': row['order_id'], 'head_sha': row['head_sha'], 'merge_sha': sha,
            'krav_sha256': proof['krav_sha256'], 'levererade_bytes_sha256': content_hash.hexdigest(),
            'besok_id': row['besok_id'], 'status': row['status'], 'saknas': row['saknas'],
            'kvitto_oforandrat_vid_omprov': True, 'publicering_aterspelad': receive,
            'robotfiltrerat_fore_sql': True, 'omarkta_besoks_id_i_provfonstret': unrelated,
            'spärrade_innan_sql': sum(status == 'spärrad före SQL' for _, status in captured)}
        return result
    return publication
