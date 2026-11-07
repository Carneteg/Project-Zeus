"""Trusted-main bridge from 253 delivery receipts to a dedicated GitHub App check.

Never executes PR code, writes receipts, merges, or changes repository settings.
Only the dedicated App can publish the required check (bind its app_id in protection).
"""
import json
import os
from pathlib import Path
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

# The workflow checks out trusted main, never the PR. -I excludes ambient imports.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from cloud.github_app import app_jwt
from scripts.merge_vakt import ack
from scripts.review_attestation import verify, InvalidProof

REPO = 'Carneteg/Project-Zeus'
PROJECT = 'zxxxmxrhvhxpvgqebqhb'
CONTEXT = 'Zeus / Oberoende granskning'
APP_SLUG = 'zeus-project-zeus-review-gate'
SHA = re.compile(r'[0-9a-f]{40}')
PROVIDERS = {
    'openai': 'openai', 'azure_openai': 'openai',
    'anthropic': 'anthropic',
    'google': 'google', 'gemini_vertex_eu': 'google', 'gemini_aistudio': 'google',
    'moonshot': 'moonshot', 'deepseek': 'deepseek', 'xiaomi_mimo': 'xiaomi',
    'mistral': 'mistral',
}


class Denied(Exception):
    """Fixed, non-sensitive explanation safe to put in a check."""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def request(url, token, method='GET', body=None):
    host = urllib.parse.urlsplit(url)
    if host.scheme != 'https' or host.hostname not in ('api.github.com', PROJECT + '.supabase.co'):
        raise Denied('Otillåten API-värd')
    req = urllib.request.Request(url, method=method, headers={
        'Authorization': 'Bearer ' + token,
        'Accept': 'application/vnd.github+json' if host.hostname == 'api.github.com' else 'application/json',
        'Content-Type': 'application/json', 'User-Agent': APP_SLUG,
        'X-GitHub-Api-Version': '2022-11-28',
        **({'apikey': token} if host.hostname.endswith('.supabase.co') else {}),
    }, data=json.dumps(body).encode() if body is not None else None)
    try:
        with urllib.request.build_opener(NoRedirect()).open(req, timeout=25) as response:
            raw = response.read(2_000_001)
        if len(raw) > 2_000_000:
            raise Denied('API-svaret är för stort')
        return json.loads(raw) if raw else {}
    except Denied:
        raise
    except Exception:
        # Provider errors can echo keys or untrusted PR content.
        raise Denied('API-anropet misslyckades; ingen granskning godkänns') from None


class GitHub:
    def __init__(self, token):
        self.token = token

    def call(self, path, method='GET', body=None):
        return request('https://api.github.com' + path, self.token, method, body)

    def repo(self, path, method='GET', body=None):
        return self.call('/repos/' + REPO + path, method, body)

    def pages(self, path):
        rows = []
        for page in range(1, 31):
            data = self.repo(path + ('&' if '?' in path else '?') + f'per_page=100&page={page}')
            if not isinstance(data, list):
                raise Denied('Ogiltigt listformat från GitHub')
            rows.extend(data)
            if len(data) < 100:
                return rows
        raise Denied('Ofullständig paginering; ingen granskning godkänns')


def installation(app_id, key):
    jwt = app_jwt(app_id, key)
    app = request('https://api.github.com/app', jwt)
    if str(app.get('id')) != app_id or app.get('slug') != APP_SLUG:
        raise Denied('Fel GitHub App; byggarens app får inte skriva granskning')
    info = request('https://api.github.com/repos/' + REPO + '/installation', jwt)
    if (info.get('account') or {}).get('login') != 'Carneteg' or type(info.get('id')) is not int:
        raise Denied('Fel appinstallation')
    token = request(f"https://api.github.com/app/installations/{info['id']}/access_tokens", jwt, 'POST', {
        'repositories': ['Project-Zeus'],
        'permissions': {'checks': 'write', 'pull_requests': 'read', 'issues': 'read', 'metadata': 'read'},
    }).get('token')
    if not isinstance(token, str) or not token:
        raise Denied('Appens begränsade token saknas')
    return token


def head_of(pr):
    head = (pr.get('head') or {}).get('sha', '')
    if pr.get('state') != 'open' or (pr.get('base') or {}).get('ref') != 'main' or not SHA.fullmatch(head):
        raise Denied('PR är inte öppen mot main med en fullständig head-SHA')
    if (pr.get('base', {}).get('repo') or {}).get('full_name') != REPO:
        raise Denied('Fel målrepo')
    return head


def receipts(number, head, key):
    query = urllib.parse.urlencode({
        'repo': 'eq.' + REPO, 'pr_nummer': 'eq.' + str(number), 'head_sha': 'eq.' + head,
        'ersatt_at': 'is.null', 'select': '*', 'limit': '2',
    })
    data = request('https://' + PROJECT + '.supabase.co/rest/v1/zeus_leveranskvitto?' + query, key)
    if not isinstance(data, list):
        raise Denied('Kvittot kunde inte läsas')
    return data


def validate(number, head, rows, files, comments, reviews, reviewer_key=None):
    if not isinstance(rows, list) or len(rows) != 1:
        raise Denied('Ett aktuellt leveranskvitto från 253 saknas eller är tvetydigt')
    row = rows[0]
    expected = {'repo': REPO, 'pr_nummer': number, 'head_sha': head, 'granskning_sha': head,
                'ci_sha': head, 'atgard': 'merge', 'ci_slutsats': 'gron', 'ersatt_at': None, 'merge_sha': None}
    if any(row.get(k) != v for k, v in expected.items()):
        raise Denied('Kvittot gäller inte denna öppna PR och exakt senaste head med grön CI')
    builder = PROVIDERS.get(row.get('byggare_leverantor'))
    reviewer = PROVIDERS.get(row.get('granskare_leverantor'))
    if not builder or not reviewer or builder == reviewer:
        raise Denied('Byggare och granskare måste ha kända, olika leverantörer')
    if not all(isinstance(row.get(k), str) and row[k].strip() for k in
               ('byggare_modell', 'granskare_modell', 'policy_version')):
        raise Denied('Modell- eller policybevis saknas')
    if not files or any(not isinstance(f, dict) or not isinstance(f.get('filename'), str)
                        or not f['filename'] or (f.get('previous_filename') is not None and
                        (not isinstance(f['previous_filename'], str) or not f['previous_filename'])) for f in files):
        raise Denied('GitHub gav ofullständiga filsökvägar')
    if len({f['filename'] for f in files}) != len(files):
        raise Denied('GitHub gav dubbla filposter')
    names = sorted({name for f in files for name in (f.get('filename'), f.get('previous_filename')) if name})
    if not names or not isinstance(row.get('filer'), list) or sorted(row['filer']) != sorted(names):
        raise Denied('Kvittot måste täcka PR:ens samtliga ändrade filer, även C-listan')
    url = row.get('granskning_url')
    prefix = f'https://github.com/{REPO}/pull/{number}#'
    if not isinstance(url, str) or not url.startswith(prefix) or not re.fullmatch(
            r'(issuecomment|pullrequestreview)-[1-9][0-9]*', url[len(prefix):]):
        raise Denied('Kvittot saknar en granskningslänk på denna PR')
    evidence = [c for c in comments + reviews if c.get('html_url') == url]
    if len(evidence) != 1 or ack(evidence, head)[0] is None:
        raise Denied('Den länkade granskningen saknas, är avfärdad eller saknar ACK för head')
    try:
        verify(row, evidence[0], reviewer_key if reviewer_key is not None else
               os.environ.get('ZEUS_CLAUDE_REVIEW_PUBLIC_KEY', ''))
    except InvalidProof as error:
        raise Denied(str(error)) from None
    # A receipt cannot overrule a currently visible NACK or request for changes.
    if ack(comments + reviews, head)[0] is None or any(
        r.get('commit_id') == head and r.get('state') == 'CHANGES_REQUESTED' for r in reviews
    ):
        raise Denied('NACK eller begärda ändringar blockerar senaste head')
    return f"Kvitto {row['id']}: {builder} byggde, {reviewer} granskade exakt {head}"


def check_pr(gh, number, key, duplicated_heads=frozenset()):
    pr = gh.repo(f'/pulls/{number}')
    head = head_of(pr)
    check = gh.repo('/check-runs', 'POST', {
        'name': CONTEXT, 'head_sha': head, 'status': 'in_progress',
        'external_id': f'{REPO}#{number}@{head}',
        'output': {'title': 'Kontrollerar oberoende granskning', 'summary': 'Läser aktuell PR och leveranskvitto.'},
    })
    if type(check.get('id')) is not int:
        raise Denied('GitHub gav inget check-id')
    conclusion = 'failure'
    try:
        if head in duplicated_heads:
            raise Denied('Samma head används av flera öppna PR:er; skapa en unik head före granskning')
        summary = validate(number, head, receipts(number, head, key),
                           gh.pages(f'/pulls/{number}/files'), gh.pages(f'/issues/{number}/comments') +
                           gh.pages(f'/pulls/{number}/comments'),
                           gh.pages(f'/pulls/{number}/reviews'))
        if head_of(gh.repo(f'/pulls/{number}')) != head:
            raise Denied('PR ändrades under kontrollen; den nya headen måste granskas')
        conclusion = 'success'
    except Denied as error:
        summary = str(error)
    except Exception:
        summary = 'Ofullständigt underlag; ingen granskning godkänns'
    complete_check(gh, check['id'], {
        'status': 'completed', 'conclusion': conclusion,
        'output': {'title': 'Oberoende granskning: ' + conclusion, 'summary': summary},
    })
    print(f'PR #{number}: {conclusion}')
    return conclusion == 'success'


def complete_check(gh, check_id, body):
    # Retrying the same PATCH is idempotent; never retry POST/create blindly.
    for attempt in range(3):
        try:
            gh.repo(f'/check-runs/{check_id}', 'PATCH', body)
            return
        except Exception:
            if attempt == 2:
                raise Denied('Slutstatus kunde inte publiceras efter tre försök') from None
            time.sleep((0.2, 0.5)[attempt])


def sweep(gh, key):
    prs = gh.pages('/pulls?state=open&base=main')
    heads = [p['head'].get('sha') for p in prs
             if isinstance(p, dict) and isinstance(p.get('head'), dict)]
    duplicated = {h for h in heads if isinstance(h, str) and heads.count(h) > 1}
    failed = False
    for pr in prs:
        number = pr.get('number') if isinstance(pr, dict) else None
        if type(number) is not int or number <= 0:
            failed = True
            print('Ogiltig PR-post; övriga PR:er kontrolleras fortfarande')
            continue
        try:
            check_pr(gh, number, key, duplicated)
        except Exception:
            failed = True
            print(f'PR #{number}: kontrollen kunde inte publiceras; fortsätter med övriga PR:er')
    if failed:
        raise Denied('Minst en kontroll kunde inte publiceras; se säkra PR-diagnoser')


def main():
    if os.environ.get('GITHUB_REPOSITORY') != REPO or os.environ.get('GITHUB_REF') != 'refs/heads/main':
        raise Denied('Grinden körs bara från betrodd main')
    token = installation(os.environ['ZEUS_REVIEW_APP_ID'], os.environ['ZEUS_REVIEW_APP_KEY'])
    gh = GitHub(token)
    key = os.environ['SUPABASE_SERVICE_ROLE_KEY']
    try:
        # Sweep on every event. Nothing from event payloads or artifacts selects executable code.
        # Listing all PRs also refreshes review dismissals, edited/deleted comments and newly registered receipts.
        sweep(gh, key)
    finally:
        # Revoke the short-lived token; no token is persisted as an artifact or job output.
        gh.call('/installation/token', 'DELETE')


if __name__ == '__main__':
    try:
        main()
    except Exception:
        print('Granskningsgrinden misslyckades. Kontrollera konfiguration och API-åtkomst.', file=sys.stderr)
        sys.exit(1)
