"""One-purpose release of #653, authorized by Tobias on 2026-11-08.

No credentials are copied between services or returned. Migration deployment
remains in zeus-drift-godkand. The owner creates the empty main-only GitHub
environment; this script verifies it and sets only the non-secret broker flag.
"""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import time
import urllib.error
import urllib.request

REPO = 'Carneteg/Project-Zeus'
PROJECT = 'zxxxmxrhvhxpvgqebqhb'
GH = 'https://api.github.com/repos/' + REPO
SB = 'https://api.supabase.com/v1/projects/' + PROJECT
EDGE = 'https://' + PROJECT + '.supabase.co/functions/v1/drift-lasare'
ENV_PATH = '/environments/zeus-readback'
INVALID_IDENTITY = 'eyJhbGciOiJub25lIn0.e30.'
ROOT = Path(__file__).resolve().parents[1]


def verify_empty_environment_audit(audit):
    try:
        stamp = dt.datetime.fromisoformat(audit['checked_at'].replace('Z', '+00:00'))
        age = (dt.datetime.now(dt.timezone.utc) - stamp).total_seconds()
        valid = (audit.get('owner') == 'Carneteg' and audit.get('approved') is True
            and audit.get('repository') == REPO and audit.get('environment') == 'zeus-readback'
            and type(audit.get('secret_count')) is int and audit['secret_count'] == 0
            and -60 <= age <= 86400
            and audit.get('read_workflow_sha256') == hashlib.sha256(
                (ROOT / '.github/workflows/zeus-readback.yml').read_bytes()).hexdigest())
    except Exception:
        valid = False
    if not valid:
        raise ReleaseError('empty_environment_owner_audit_required')


class ReleaseError(Exception):
    pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def http(url, method, token=None, data=None, extra_headers=None):
    headers = {'Accept': 'application/json', 'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    if extra_headers:
        if set(extra_headers) != {'apikey'}:
            raise ReleaseError('headers_denied')
        headers.update(extra_headers)
    req = urllib.request.Request(url, method=method, headers=headers,
        data=None if data is None else json.dumps(data).encode())
    try:
        try:
            response = urllib.request.build_opener(NoRedirect()).open(req, timeout=20)
        except urllib.error.HTTPError as error:
            response = error
        with response:
            raw = response.read(262145)
            if len(raw) > 262144:
                raise ReleaseError('response_limit')
            return response.code, json.loads(raw) if raw else None
    except Exception:
        raise ReleaseError('request_failed') from None


def require(code, allowed):
    if code not in allowed:
        raise ReleaseError('unexpected_http_status_' + str(code))


def verify_environment(call):
    code, env = call(ENV_PATH)
    require(code, {200})
    policy = env.get('deployment_branch_policy') or {}
    if env.get('name') != 'zeus-readback' or policy != {'protected_branches': False, 'custom_branch_policies': True}:
        raise ReleaseError('environment_not_main_only')
    code, rules = call(ENV_PATH + '/deployment-branch-policies?per_page=100')
    require(code, {200})
    items = rules.get('branch_policies', [])
    if rules.get('total_count') != 1 or len(items) != 1 or items[0].get('name') != 'main' or items[0].get('type') != 'branch':
        raise ReleaseError('environment_not_main_only')


def verify_release_context(env):
    if (env.get('GITHUB_REPOSITORY') != REPO or env.get('GITHUB_REF') != 'refs/heads/main'
            or env.get('GITHUB_EVENT_NAME') != 'workflow_dispatch'
            or env.get('GITHUB_ACTOR') != 'Carneteg' or env.get('GITHUB_ACTOR_ID') != '83163288'
            or env.get('GITHUB_TRIGGERING_ACTOR') != 'Carneteg'
            or not re.fullmatch('[a-f0-9]{40}', env.get('GITHUB_SHA', ''))):
        raise ReleaseError('untrusted_release_context')


def activate(mode, env=None, send=http, pause=time.sleep, audit=None):
    env = os.environ if env is None else env
    if mode != 'enable':
        raise ReleaseError('unknown_release_mode')
    verify_release_context(env)
    token = env.get('ZEUS_RELEASE_GITHUB_TOKEN')
    if not token:
        raise ReleaseError('missing_github_identity')
    def gh(path, method='GET', data=None):
        return send(GH + path, method, token, data)
    if audit is None:
        audit = json.loads((ROOT / 'supabase/migrations/DRIFT_JA.json').read_text(encoding='utf-8')).get('readback_environment_audit', {})
    verify_empty_environment_audit(audit)
    verify_environment(gh)
    key = env.get('SUPABASE_ACCESS_TOKEN')
    if not key:
        raise ReleaseError('missing_supabase_identity')
    code, migrations = send(SB + '/database/migrations', 'GET', key)
    require(code, {200})
    if not isinstance(migrations, list) or not any(m.get('name') == '267_drift_laskvitto' for m in migrations):
        raise ReleaseError('migration_267_missing')
    code, function = send(SB + '/functions/drift-lasare', 'GET', key)
    require(code, {200})
    if function.get('verify_jwt') is not False or function.get('status') != 'ACTIVE':
        raise ReleaseError('broker_not_ready')
    def set_flag(value):
        code, _ = send(SB + '/secrets', 'POST', key, [{'name': 'ZEUS_READBACK_ENABLED', 'value': value}])
        require(code, {200, 201})
    phase = 'enable_write'
    try:
        set_flag('1')
        # Poll only read-only probes; never repeat the enable write. A supplied
        # invalid bearer reaches the handler's verifier, unlike a missing header.
        for attempt in range(9):
            phase = 'missing_identity_probe'
            code, _ = send(EDGE, 'POST', None, {})
            if code == 401:
                phase = 'invalid_identity_probe'
                code, _ = send(EDGE, 'POST', INVALID_IDENTITY, {})
                if code != 401:
                    raise ReleaseError('invalid_identity_accepted')
                return
            if code != 503 or attempt == 8:
                raise ReleaseError('activation_probe_failed')
            pause(5)
    except Exception as error:
        cause = str(error) if isinstance(error, ReleaseError) else 'request_failed'
        if cause not in {'request_failed', 'invalid_identity_accepted', 'activation_probe_failed'} and not re.fullmatch(r'unexpected_http_status_[1-5][0-9]{2}', cause):
            cause = 'request_failed'
        try:
            set_flag('0')
        except Exception:
            raise ReleaseError(phase + ':' + cause + ':disable_unconfirmed') from None
        raise ReleaseError(phase + ':' + cause + ':disable_requested') from None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['enable'])
    args = parser.parse_args()
    try:
        activate(args.mode)
        print('Readback flag enabled; bound live OIDC receipt is still required.')
        return 0
    except ReleaseError as error:
        print('Readback release stopped: ' + str(error))
        return 1
    except Exception:
        print('Readback release failed; no automatic retry. Check fixed prerequisites and HTTP status.')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
