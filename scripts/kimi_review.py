"""Manual exact-head review. Never check out or execute PR code. No DB/provider key in CI."""
import argparse
import base64
import hashlib
import json
import os
import re
import urllib.parse
import urllib.request
import urllib.error
from pathlib import Path

REPO = 'Carneteg/Project-Zeus'
AUDIENCE = 'zeus-kimi-review:zxxxmxrhvhxpvgqebqhb'
ENDPOINT = 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/pr-granskare'
SHA = re.compile(r'[a-f0-9]{40}\Z')
UUID = re.compile(r'[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}\Z')
MAX_BYTES = 1_500_000


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class ReviewFailure(Exception):
    pass


def sha(value):
    if not isinstance(value, str) or not SHA.fullmatch(value):
        raise ReviewFailure('invalid_sha')
    return value


def packet_digest(value):
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, separators=(',', ':')).encode('utf-8')).hexdigest()


class API:
    def __init__(self, env=None, opener=None):
        self.env = os.environ if env is None else env
        self.open = opener or urllib.request.build_opener(NoRedirect()).open

    def request(self, url, *, token, data=None, limit=4_000_000, timeout=30, capture_receipt=False):
        try:
            headers = {'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json'}
            payload = None if data is None else json.dumps(data, ensure_ascii=False).encode('utf-8')
            if payload is not None:
                headers['Content-Type'] = 'application/json'
            req = urllib.request.Request(url, headers=headers, data=payload)
            with self.open(req, timeout=timeout) as res:
                raw = res.read(limit + 1)
            if len(raw) > limit:
                raise ValueError()
            return json.loads(raw.decode('utf-8'))
        except urllib.error.HTTPError as error:
            if capture_receipt and url == ENDPOINT:
                receipt_id = None
                try:
                    body = error.read(4097)
                    value = json.loads(body) if len(body) <= 4096 else {}
                    candidate = value.get('receipt_id')
                    if isinstance(candidate, str) and UUID.fullmatch(candidate):
                        receipt_id = candidate
                except Exception:
                    pass
                # Only a strictly validated UUID crosses this boundary, never provider text.
                return {'kind': 'unsettled', 'receipt_id': receipt_id}
            raise ReviewFailure('request_failed') from None
        except Exception:
            # Network exceptions, HTML and error bodies can echo credentials. Do not print them.
            raise ReviewFailure('request_failed') from None

    def github(self, path):
        if not path.startswith('/') or '..' in path.split('/'):
            raise ReviewFailure('invalid_api_path')
        return self.request('https://api.github.com/repos/' + REPO + path, token=self.env['GITHUB_TOKEN'])

    def identity(self):
        env = self.env
        if (env.get('GITHUB_REPOSITORY') != REPO or env.get('GITHUB_REF') != 'refs/heads/main'
                or env.get('GITHUB_EVENT_NAME') != 'workflow_dispatch' or env.get('GITHUB_RUN_ATTEMPT') != '1'
                or env.get('GITHUB_ACTOR') != 'Carneteg'):
            raise ReviewFailure('untrusted_workflow')
        sha(env.get('GITHUB_SHA'))
        p = urllib.parse.urlsplit(env.get('ACTIONS_ID_TOKEN_REQUEST_URL', ''))
        if (p.scheme != 'https' or not re.fullmatch(r'[a-z0-9][a-z0-9-]*\.actions\.githubusercontent\.com', p.hostname or '')
                or p.username or p.password or p.port or p.fragment):
            raise ReviewFailure('untrusted_oidc_endpoint')
        query = [(k, v) for k, v in urllib.parse.parse_qsl(p.query) if k != 'audience'] + [('audience', AUDIENCE)]
        url = urllib.parse.urlunsplit(p._replace(query=urllib.parse.urlencode(query)))
        value = self.request(url, token=env['ACTIONS_ID_TOKEN_REQUEST_TOKEN'], limit=32768)['value']
        if not isinstance(value, str) or not value or len(value) > 16384:
            raise ReviewFailure('invalid_identity')
        return value

    def broker(self, identity, request):
        return self.request(ENDPOINT, token=identity, data=request, timeout=150, capture_receipt=True)


def current(api, number, expected_head):
    pr = api.github(f'/pulls/{number}')
    if (pr.get('state') != 'open' or pr.get('base', {}).get('ref') != 'main'
            or pr.get('base', {}).get('repo', {}).get('full_name') != REPO
            or pr.get('head', {}).get('repo', {}).get('full_name') != REPO
            or pr.get('head', {}).get('sha') != expected_head):
        raise ReviewFailure('pr_changed_or_wrong_repository')
    sha(pr['base']['sha'])
    return pr


def tree(api, commit):
    result = api.github(f'/git/trees/{sha(commit)}?recursive=1')
    if result.get('truncated') is not False:
        raise ReviewFailure('tree_incomplete')
    return {r['path']: r for r in result['tree']}


def content(api, entries, path):
    item = entries.get(path)
    if item is None:
        return None
    if item.get('type') != 'blob' or item.get('mode') not in ('100644', '100755'):
        raise ReviewFailure('unsupported_file_type')
    oid = sha(item['sha'])
    result = api.github(f'/git/blobs/{oid}')
    try:
        if result.get('encoding') != 'base64' or result.get('sha') != oid:
            raise ValueError()
        raw = base64.b64decode(''.join(result['content'].split()), validate=True)
        if len(raw) != result['size'] or len(raw) > MAX_BYTES or b'\0' in raw:
            raise ValueError()
        if hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() != oid:
            raise ValueError()
        return raw.decode('utf-8')
    except Exception:
        raise ReviewFailure('blob_unverified') from None


def packet(api, number, head):
    sha(head)
    if type(number) is not int or number < 1:
        raise ReviewFailure('invalid_pr')
    pr = current(api, number, head)
    base = pr['base']['sha']
    # PR files use a three-dot comparison, not the current base tip. Keep
    # base_sha for freshness/quote binding, but read predecessors at merge-base.
    comparison = api.github(f'/compare/{base}...{head}?per_page=1')
    if (not isinstance(comparison, dict)
            or not isinstance(comparison.get('base_commit'), dict)
            or comparison['base_commit'].get('sha') != base
            or not isinstance(comparison.get('merge_base_commit'), dict)):
        raise ReviewFailure('merge_base_unverified')
    merge_base = comparison['merge_base_commit'].get('sha')
    if not isinstance(merge_base, str) or not SHA.fullmatch(merge_base):
        raise ReviewFailure('merge_base_unverified')
    changed = []
    for page in range(1, 12):
        batch = api.github(f'/pulls/{number}/files?per_page=100&page={page}')
        if not isinstance(batch, list):
            raise ReviewFailure('file_list_invalid')
        changed.extend(batch)
        if not batch:
            break
    if not changed or len(changed) != pr['changed_files'] or len(changed) > 1000:
        raise ReviewFailure('file_list_incomplete')
    before, after = tree(api, merge_base), tree(api, head)
    files = []
    for f in changed:
        path = f['filename']
        if (not isinstance(path, str) or path.startswith('/') or '\\' in path
                or any(x in ('', '.', '..', '.git') for x in path.split('/'))):
            raise ReviewFailure('invalid_file_path')
        previous = f.get('previous_filename', path)
        old = None if f['status'] == 'added' else content(api, before, previous)
        new = None if f['status'] == 'removed' else content(api, after, path)
        if (f['status'] != 'added' and old is None) or (f['status'] != 'removed' and new is None):
            raise ReviewFailure('file_missing')
        files.append({'path': path, 'before': old, 'after': new})
    if len({f['path'] for f in files}) != len(files):
        raise ReviewFailure('file_list_invalid')
    checks = api.github(f'/commits/{head}/check-runs?per_page=100')
    statuses = api.github(f'/commits/{head}/status')
    if checks['total_count'] != len(checks['check_runs']) or statuses['total_count'] != len(statuses['statuses']):
        raise ReviewFailure('checks_incomplete')
    discussion = []
    for page in range(1, 12):
        batch = api.github(f'/issues/{number}/comments?per_page=100&page={page}')
        if not isinstance(batch, list):
            raise ReviewFailure('discussion_incomplete')
        discussion.extend({'id': c['id'], 'body': c['body']} for c in batch)
        if not batch:
            break
    else:
        raise ReviewFailure('discussion_incomplete')
    result = {'repo': REPO, 'pr': number, 'base_sha': base, 'head_sha': head, 'builder_provider': 'openai',
              'changed_files': len(files), 'files': files, 'context': json.dumps(
                  {'merge_base_sha': merge_base, 'pr_body': pr.get('body', ''), 'discussion': discussion}, ensure_ascii=False),
              'checks': [{'name': c['name'], 'status': c['status'], 'conclusion': c['conclusion']} for c in checks['check_runs']]
                        + [{'name': s['context'], 'state': s['state']} for s in statuses['statuses']]}
    if len(json.dumps(result, ensure_ascii=False).encode()) > MAX_BYTES:
        raise ReviewFailure('packet_too_large')
    if current(api, number, head)['base']['sha'] != base:
        raise ReviewFailure('base_changed')
    return result


def run(api, number, head, cap, execute=False):
    if not isinstance(cap, (int, float)) or isinstance(cap, bool) or not 0 < cap <= 50:
        raise ReviewFailure('invalid_budget')
    identity = api.identity()  # Verify the trusted execution context before reading private code.
    p = packet(api, number, head)
    body = {'packet': p, 'mode': 'quote', 'max_cost_sek': cap}
    quote = api.broker(identity, body)
    if (quote.get('kind') != 'quote' or quote.get('quote', {}).get('head_sha') != head
            or quote['quote'].get('base_sha') != p['base_sha'] or quote['quote'].get('model') != 'kimi-k3'
            or quote['quote'].get('provider') != 'moonshot' or quote['quote'].get('packet_sha256') != packet_digest(p)
            or not isinstance(quote.get('quote_sha256'), str) or not re.fullmatch(r'[a-f0-9]{64}', quote['quote_sha256'])
            or not 0 < quote['quote'].get('reserved_sek', -1) <= cap):
        raise ReviewFailure('quote_unverified')
    if not execute:
        return quote
    if current(api, number, head)['base']['sha'] != p['base_sha']:
        raise ReviewFailure('base_changed')
    body.update(mode='review', quote_sha256=quote['quote_sha256'])
    try:
        result = api.broker(identity, body)  # One call only. Never retry uncertain delivery.
    except ReviewFailure:
        result = {'kind': 'unsettled', 'receipt_id': None}
    if result.get('kind') == 'unsettled':
        return {'kind': 'unsettled', 'receipt_id': result.get('receipt_id'), 'cost_sek': None,
                'quote': quote['quote'], 'quote_sha256': quote['quote_sha256'],
                'requested_by': {'run_id': api.env['GITHUB_RUN_ID'], 'sha': api.env['GITHUB_SHA']}}
    if (result.get('kind') not in ('review', 'review_invalid') or result.get('quote') != quote['quote']
            or result.get('quote_sha256') != quote['quote_sha256']
            or result.get('verified_by') != {'run_id': api.env['GITHUB_RUN_ID'], 'sha': api.env['GITHUB_SHA']}
            or not UUID.fullmatch(result.get('receipt_id', ''))
            or type(result.get('cost_sek')) not in (int, float) or not 0 <= result['cost_sek'] <= cap):
        raise ReviewFailure('receipt_unverified')
    # Paid work stays visible even if the PR moved while Kimi was reading.
    try:
        latest = current(api, number, head)
        result['current_head'] = latest['base']['sha'] == p['base_sha']
    except ReviewFailure:
        result['current_head'] = False
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--pr', type=int, default=os.environ.get('REVIEW_PR'))
    parser.add_argument('--head', default=os.environ.get('REVIEW_HEAD'))
    parser.add_argument('--cap', type=float, default=os.environ.get('REVIEW_CAP', '50'))
    parser.add_argument('--execute', action='store_true')
    args = parser.parse_args()
    try:
        result = run(API(), args.pr, args.head, args.cap, args.execute or os.environ.get('REVIEW_EXECUTE') == 'true')
        Path('kimi-review-receipt.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print('Granskningskvitto sparat; ingen merge eller driftsättning utförd.')
        return 0 if result['kind'] == 'quote' or (result['kind'] == 'review' and result['current_head']) else 1
    except Exception:
        print('Granskningen kunde inte verifieras. Ingen automatisk omkörning; avräkning kan vara okänd.')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())

