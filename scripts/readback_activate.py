"""One-purpose release of #653, authorized by Tobias on 2026-11-08.

No credentials are copied between services or returned. Migration deployment
remains in zeus-drift-godkand; this script only configures the read environment
and sets the broker's non-secret activation flag after that migration exists.
"""
import argparse
import json
import os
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


class ReleaseError(Exception):
    pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def http(url, method, token=None, data=None):
    headers = {'Accept': 'application/json', 'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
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


def verify_environment(call, empty=False):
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
    if empty:
        code, secrets = call(ENV_PATH + '/secrets?per_page=100')
        require(code, {200})
        if secrets.get('total_count') != 0 or secrets.get('secrets') != []:
            raise ReleaseError('readback_environment_has_secrets')


def activate(mode, env=None, send=http, pause=time.sleep):
    env = os.environ if env is None else env
    if (env.get('GITHUB_REPOSITORY') != REPO or env.get('GITHUB_REF') != 'refs/heads/main'
            or env.get('GITHUB_EVENT_NAME') != 'workflow_dispatch'
            or not re.fullmatch('[a-f0-9]{40}', env.get('GITHUB_SHA', ''))):
        raise ReleaseError('untrusted_release_context')
    token = env.get('ZEUS_RELEASE_GITHUB_TOKEN')
    if not token:
        raise ReleaseError('missing_github_identity')
    def gh(path, method='GET', data=None):
        return send(GH + path, method, token, data)
    if mode == 'configure':
        code, _ = gh(ENV_PATH)
        require(code, {200, 404})
        if code == 404:
            code, _ = gh(ENV_PATH, 'PUT', {'deployment_branch_policy':
                {'protected_branches': False, 'custom_branch_policies': True}})
            require(code, {200, 201})
            code, _ = gh(ENV_PATH + '/deployment-branch-policies', 'POST', {'name': 'main', 'type': 'branch'})
            require(code, {200, 201})
        # Existing mismatched environments are never silently reset or widened.
        verify_environment(gh, empty=True)
    elif mode == 'enable':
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
        code, _ = send(SB + '/secrets', 'POST', key, [{'name': 'ZEUS_READBACK_ENABLED', 'value': '1'}])
        require(code, {200, 201})
        # Poll only the authentication probe, never repeat a state-changing request.
        for attempt in range(9):
            code, _ = send(EDGE, 'POST', None, {})
            if code == 401:
                return
            if code != 503 or attempt == 8:
                raise ReleaseError('activation_probe_failed')
            pause(5)
    else:
        raise ReleaseError('unknown_release_mode')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['configure', 'enable'])
    args = parser.parse_args()
    try:
        activate(args.mode)
        print('Readback release step verified: ' + args.mode)
        return 0
    except Exception:
        print('Readback release failed; no automatic retry. Check fixed prerequisites and HTTP status.')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
