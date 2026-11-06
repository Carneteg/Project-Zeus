"""One-shot V5 workflow dispatch and in-workflow database binding.

The database nonce is consumed before GitHub is contacted.  Any uncertain
HTTP outcome remains uncertain: this module never retries or releases it.

242: the dispatch uses a short-lived installation token of the GitHub App
"Zeus byggare" (cloud.github_app.installation_token_dispatch: only
Carneteg/Project-Zeus, Actions: write and Metadata: read), from
ZEUS_BYGGARE_APP_ID and ZEUS_BYGGARE_APP_KEY, so the run is started by the
bot and never with a personal token.  The token is fetched only after a new
reservation, and never logged.
"""
import argparse
import json
import os
import re

from cloud import github_app
from cloud.preview_http import bounded_request
from cloud.publish_validate import PublicationRejected
from cloud.rpc_http import CloudRPC


REPOSITORY = 'Carneteg/Project-Zeus'
WORKFLOW = '.github/workflows/zeus-build-live.yml'
WORKFLOW_API = 'zeus-build-live.yml'
REF = 'refs/heads/main'
GITHUB_HOST = 'api.github.com'
MARKER = re.compile(r'ZEUS_CLOUD_AUTH_V5_[0-9]{8}')
UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}')
SHA = re.compile(r'[0-9a-f]{40}')


class DispatchUnknown(RuntimeError):
    """GitHub may have accepted the one permitted request."""


class DispatchRejected(RuntimeError):
    """GitHub returned a terminal non-success response; no retry is allowed."""


def _exact(value, pattern, label):
    if not isinstance(value, str) or pattern.fullmatch(value) is None:
        raise PublicationRejected('Invalid V5 ' + label)
    return value


def _identity(marker, task_id, sha, nonce=None):
    values = {
        'marker': _exact(marker, MARKER, 'marker'),
        'task_id': _exact(task_id, UUID, 'task identity'),
        'sha': _exact(sha, SHA, 'commit identity'),
    }
    if nonce is not None:
        values['nonce'] = _exact(nonce, UUID, 'dispatch nonce')
    return values


def _receipt(value, expected, *, require_new=None):
    if not isinstance(value, dict) or type(value.get('ny')) is not bool:
        raise PublicationRejected('Invalid V5 dispatch receipt')
    if require_new is not None and value['ny'] is not require_new:
        raise PublicationRejected('Unexpected V5 dispatch receipt state')
    pairs = {
        'task_id': expected['task_id'], 'github_repository': REPOSITORY,
        'github_workflow': WORKFLOW, 'github_ref': REF, 'github_sha': expected['sha'],
    }
    if any(value.get(key) != wanted for key, wanted in pairs.items()):
        raise PublicationRejected('V5 dispatch receipt identity mismatch')
    _exact(value.get('dispatch_nonce'), UUID, 'dispatch nonce')
    return value


def reserve(rpc, *, marker, task_id, sha, price_sek_per_minute, max_minutes,
            price_source, price_sha256, price_checked_at):
    identity = _identity(marker, task_id, sha)
    result = rpc('zeus_v5_dispatch_reservera', {
        'p_markor': identity['marker'], 'p_bygg_task_id': identity['task_id'],
        'p_github_repository': REPOSITORY, 'p_github_workflow': WORKFLOW,
        'p_github_ref': REF, 'p_github_sha': identity['sha'],
        'p_pris_sek_per_minut': price_sek_per_minute,
        'p_max_minuter': max_minutes, 'p_pris_kalla': price_source,
        'p_pris_sha256': price_sha256,
        'p_pris_kontrollerad_at': price_checked_at,
    })
    return _receipt(result, identity)


def dispatch_if_new(receipt, token, *, request=bounded_request):
    if receipt.get('ny') is False:
        return {'dispatched': False, 'reason': 'existing_reservation'}
    expected = _identity(receipt.get('marker'), receipt.get('task_id'),
                         receipt.get('github_sha'), receipt.get('dispatch_nonce'))
    if (not isinstance(token, str) or not token or len(token) > 8192
            or any(ord(c) <= 32 or ord(c) >= 127 for c in token)):
        raise PublicationRejected('Invalid GitHub dispatch credential')
    body = json.dumps({'ref': 'main', 'inputs': {
        'task_id': receipt['task_id'], 'v5_marker': receipt.get('marker'),
        'v5_dispatch_nonce': receipt['dispatch_nonce'], 'v5_sha': receipt['github_sha'],
    }}, ensure_ascii=True, separators=(',', ':')).encode()
    headers = {'Authorization': 'Bearer ' + token,
               'X-GitHub-Api-Version': '2022-11-28',
               'Content-Type': 'application/json', 'Accept': 'application/vnd.github+json'}
    try:
        status, raw = request(GITHUB_HOST,
            f'/repos/{REPOSITORY}/actions/workflows/{WORKFLOW_API}/dispatches',
            headers, 4096, method='POST', body=body)
    except Exception:
        raise DispatchUnknown('GitHub dispatch outcome unknown; never retry') from None
    if status == 204 and raw == b'':
        return {'dispatched': True}
    if status in (400, 401, 403, 404, 422):
        raise DispatchRejected('GitHub rejected dispatch; never retry')
    raise DispatchUnknown('GitHub dispatch outcome unknown; never retry')


def reserve_and_dispatch(rpc, token_provider, request=bounded_request, **values):
    receipt = reserve(rpc, **values)
    receipt = {**receipt, 'marker': values['marker']}
    if receipt['ny'] is False:
        return {'dispatched': False, 'reason': 'existing_reservation'}
    token = token_provider()
    try:
        return dispatch_if_new(receipt, token, request=request)
    finally:
        # 242: an app token is revoked after the one dispatch, also on error.
        revoke = getattr(token_provider, 'revoke', None)
        if revoke is not None:
            revoke(token, request=request)


def revoke_app_token(token, *, request=bounded_request):
    """Best effort: DELETE /installation/token. Never raises and never logs the token."""
    try:
        request(GITHUB_HOST, '/installation/token',
                {'Authorization': 'Bearer ' + token, 'X-GitHub-Api-Version': '2022-11-28',
                 'Accept': 'application/vnd.github+json'}, 4096, method='DELETE')
    except Exception:
        pass


def app_token_provider(env, *, issue=None):
    """A provider that asks the app for a dispatch token when called (after the reservation)."""
    def provider():
        mint = issue or github_app.installation_token_dispatch
        return mint(env.get('ZEUS_BYGGARE_APP_ID', ''), env.get('ZEUS_BYGGARE_APP_KEY', ''))
    provider.revoke = revoke_app_token
    return provider


def bind_environment(rpc, env):
    identity = _identity(env.get('ZEUS_V5_MARKER'), env.get('ZEUS_TARGET_TASK_ID'),
                         env.get('ZEUS_V5_SHA'), env.get('ZEUS_V5_DISPATCH_NONCE'))
    try:
        run_id, attempt = int(env.get('GITHUB_RUN_ID', '')), int(env.get('GITHUB_RUN_ATTEMPT', ''))
    except (TypeError, ValueError):
        raise PublicationRejected('Invalid GitHub run identity') from None
    workflow_ref = f'{REPOSITORY}/{WORKFLOW}@{REF}'
    if (env.get('GITHUB_ACTIONS') != 'true' or env.get('GITHUB_EVENT_NAME') != 'workflow_dispatch'
            or env.get('GITHUB_REPOSITORY') != REPOSITORY or env.get('GITHUB_REF') != REF
            or env.get('GITHUB_WORKFLOW_REF') != workflow_ref or env.get('GITHUB_SHA') != identity['sha']
            or run_id <= 0 or attempt != 1):
        raise PublicationRejected('V5 workflow identity mismatch')
    result = rpc('zeus_v5_dispatch_bind', {
        'p_markor': identity['marker'], 'p_dispatch_nonce': identity['nonce'],
        'p_bygg_task_id': identity['task_id'], 'p_github_repository': REPOSITORY,
        'p_github_workflow': WORKFLOW, 'p_github_ref': REF,
        'p_github_sha': identity['sha'], 'p_run_id': run_id, 'p_run_attempt': attempt,
    })
    if (not isinstance(result, dict) or result.get('run_id') != run_id
            or result.get('run_attempt') != 1
            or any(result.get(k) != v for k, v in {
                'task_id': identity['task_id'], 'github_repository': REPOSITORY,
                'github_workflow': WORKFLOW, 'github_ref': REF,
                'github_sha': identity['sha']}.items())):
        raise PublicationRejected('V5 bind receipt identity mismatch')
    return result


def main(argv=None):
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest='command', required=True)
    sub.add_parser('bind')
    launch = sub.add_parser('dispatch')
    launch.add_argument('--marker', required=True)
    launch.add_argument('--task-id', required=True)
    launch.add_argument('--sha', required=True)
    launch.add_argument('--price-sek-per-minute', required=True, type=float)
    launch.add_argument('--max-minutes', required=True, type=int)
    launch.add_argument('--price-source', required=True)
    launch.add_argument('--price-sha256', required=True)
    launch.add_argument('--price-checked-at', required=True)
    args = parser.parse_args(argv)
    try:
        rpc = CloudRPC(api_key=os.environ.get('SUPABASE_SERVICE_ROLE_KEY', ''))
        if args.command == 'bind':
            bind_environment(rpc, os.environ)
            print('V5 workflow identity bound')
        else:
            reserve_and_dispatch(rpc, app_token_provider(os.environ),
                marker=args.marker, task_id=args.task_id, sha=args.sha,
                price_sek_per_minute=args.price_sek_per_minute,
                max_minutes=args.max_minutes, price_source=args.price_source,
                price_sha256=args.price_sha256,
                price_checked_at=args.price_checked_at)
            print('V5 dispatch decision completed')
        return 0
    except DispatchUnknown:
        print('V5 dispatch outcome unknown; reservation retained and no retry allowed')
        return 70
    except Exception:
        print('V5 dispatch binding blocked')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
