"""Short-lived installation token for the GitHub App "Zeus byggare" (migration 186, step 1b).

installation_token is for the projects' own organisation and never for Carneteg. The self-build lane
(migration 211, docs/plan/SJALVBYGGE.md) has its own function, installation_token_sjalv, which reaches
exactly one repository, Carneteg/Project-Zeus, through that repository's installation, with Contents and
Pull requests at most and never Administration or Workflows. Nothing here can merge: the owner merges.
240: an imported repository (237, for example Carneteg/Mingle) is reached only through installation_token_import,
which looks the installation up through that repository and is limited to it: read-only for verification, and at
most Contents and Pull requests for the build lane.
The private key comes from the workflow environment, is written to a 0600 temporary file only
for the openssl signature and is removed immediately. Neither the key nor any token is logged
or returned in an error. No third-party action or package is needed: openssl is part of the
GitHub-hosted runner.
"""
import base64
import http.client
import json
import os
import re
import subprocess
import sys
import tempfile
import time

from cloud.preview_http import ResponseTooLarge, _bounded_request, bounded_request
from cloud.publish_flow import PublicationPending

ORG = re.compile(r'[A-Za-z0-9][A-Za-z0-9-]{0,38}')
APP_ID = re.compile(r'[1-9][0-9]{0,15}')
# Provisioning needs to create the repository; a build later needs only Contents for one repository.
PROVISION_PERMISSIONS = {'administration': 'write', 'contents': 'write', 'workflows': 'write', 'metadata': 'read'}
# Steg 3: byggaren läser repot; publiceringen pushar grenen, öppnar och mergar PR:en och läser
# projektets CI. Checks och statuses kan bara läsas.
BUILD_READ_PERMISSIONS = {'contents': 'read', 'metadata': 'read'}
PUBLISH_PERMISSIONS = {'contents': 'write', 'pull_requests': 'write', 'checks': 'read',
                       'statuses': 'read', 'metadata': 'read'}
ALLOWED_PERMISSIONS = ('administration', 'contents', 'metadata', 'pull_requests', 'checks', 'statuses', 'workflows')
# 211: självbygget. Exakt ett repo, och aldrig administration eller workflows (en push som rör
# .github/workflows nekas då av GitHub, utöver cloud/sjalvvakt.py).
SJALV_OWNER = 'Carneteg'
SJALV_REPO = 'Project-Zeus'
SJALV_PERMISSIONS = {'contents': 'write', 'pull_requests': 'write', 'checks': 'read',
                     'statuses': 'read', 'metadata': 'read'}
# Livepubliceringen av typ 'zeus' (cloud/live_pipeline.py) pushar bara en ny gren: ls-remote och push.
LIVE_PUSH_PERMISSIONS = {'contents': 'write', 'metadata': 'read'}


# Uppslaget av installationen görs om efter så här många sekunder när GitHub inte svarar. Utan omförsök stannade hela
# byggordern på ett enda tappat svar (9, 22 och 23 december 2026). Värsta fallet, fyra anrop som alla når sina
# tidsgränser (cirka 70 s var) plus 22 s väntan, är cirka 300 s och ryms i JWT:ns 480 s.
LOOKUP_VANTA = (2, 5, 15)
LOOKUP_IGEN = (500, 502, 503, 504)
NATFEL = (PublicationPending, OSError, http.client.HTTPException, subprocess.SubprocessError, ValueError)


class AppTokenError(Exception):
    """Carries no provider message, key or token."""


class GitHubSvaradeInte(AppTokenError):
    """GitHub never answered the installation lookup, not even when it was repeated. Nothing was refused and no
    token was issued, so the same order can be started again later."""


def _installation_diagnostic(stage, kind, status):
    """Emit only fixed labels and a validated HTTP status, never provider data."""
    code = str(status) if type(status) is int and 100 <= status <= 599 else 'unknown'
    try:
        print(f'GitHub App installation: stage={stage} kind={kind} status={code}', file=sys.stderr)
    except Exception:  # noqa: BLE001  Diagnostic failures must not replace the original failure.
        pass  # An unavailable log stream must not change the original error contract.


def _b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=')


def _sign_with_openssl(message, key_pem):
    fd, path = tempfile.mkstemp(prefix='zeus-app-', suffix='.pem')
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w') as handle:
            handle.write(key_pem)
        out = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', path], input=message,
                             capture_output=True, timeout=10, check=True)
        return out.stdout
    except Exception:
        raise AppTokenError('signature') from None
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def app_jwt(app_id, key_pem, *, now=None, sign=_sign_with_openssl):
    if not isinstance(app_id, str) or not APP_ID.fullmatch(app_id):
        raise AppTokenError('app_id')
    if not isinstance(key_pem, str) or '-----BEGIN' not in key_pem or len(key_pem) > 16384:
        raise AppTokenError('key')
    issued = int(time.time() if now is None else now) - 60
    header = _b64(json.dumps({'alg': 'RS256', 'typ': 'JWT'}, separators=(',', ':')).encode())
    payload = _b64(json.dumps({'iat': issued, 'exp': issued + 540, 'iss': app_id},
                              separators=(',', ':')).encode())
    unsigned = header + b'.' + payload
    signature = sign(unsigned, key_pem)
    if not isinstance(signature, bytes) or not 64 <= len(signature) <= 1024:
        raise AppTokenError('signature')
    return (unsigned + b'.' + _b64(signature)).decode()


def _svarade_inte(error):
    """True only when every link in the error chain is an ordinary network failure.

    _bounded_request turns every Exception into PublicationPending, also the one a SIGTERM handler raises to stop
    the build. That one is kept in __context__, and it must stop the run, never start another attempt."""
    while error is not None:
        if isinstance(error, ResponseTooLarge) or not isinstance(error, NATFEL):
            return False
        error = error.__context__
    return True


def _lookup(request, path, headers):
    """Look the installation up; GitHub not answering (no reply, 500, 502, 503, 504) is tried again.

    Only this read is repeated. The POST that issues a token is not: a lost reply could leave a valid token
    that nobody can revoke. A refusal (401, 403, 404) and an oversized reply are final at once. When the last
    attempt goes unanswered too, GitHubSvaradeInte tells the caller that nothing was refused."""
    for vanta in (*LOOKUP_VANTA, None):
        try:
            status, raw = request('api.github.com', path, headers, 65536, method='GET')
            if status not in LOOKUP_IGEN:
                return status, raw
            kind = 'http'
        except Exception as error:
            if not _svarade_inte(error):
                raise
            kind, status = 'transport', None
        if vanta is None:
            _installation_diagnostic('lookup', kind, status)
            raise GitHubSvaradeInte('installation')
        _installation_diagnostic('lookup-retry', kind, status)
        time.sleep(vanta)


def installation_token(org, app_id, key_pem, *, permissions=None, repositories=None,
                       request=bounded_request, sign=_sign_with_openssl, now=None):
    """Return a token valid for at most one hour, limited to the given permissions and repositories."""
    if not isinstance(org, str) or not ORG.fullmatch(org) or org.lower() == 'carneteg':
        raise AppTokenError('org')
    perms = dict(permissions or PROVISION_PERMISSIONS)
    if not perms or any(k not in ALLOWED_PERMISSIONS or v not in ('read', 'write')
                        or (k in ('checks', 'statuses', 'metadata') and v != 'read')
                        for k, v in perms.items()) or ('workflows' in perms and 'administration' not in perms):
        # Workflows (projektmallens CI) bara tillsammans med provisioneringens Administration.
        raise AppTokenError('permissions')
    if repositories is not None and (not isinstance(repositories, list) or not 1 <= len(repositories) <= 5
                                     or not all(isinstance(r, str) and re.fullmatch('[a-z0-9][a-z0-9-]{1,28}[a-z0-9]', r)
                                                for r in repositories)):
        raise AppTokenError('repositories')
    token = app_jwt(app_id, key_pem, now=now, sign=sign)
    headers = {'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json',
               'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'Zeus-byggare',
               'Content-Type': 'application/json'}
    stage, kind, status = 'lookup', 'transport', None
    try:
        status, raw = _lookup(request, '/orgs/' + org + '/installation', headers)
        kind = 'http'
        if status != 200:
            raise ValueError()
        kind = 'response'
        value = json.loads(raw)
        installation = value.get('id') if isinstance(value, dict) else None
        account = (value.get('account') or {}).get('login') if isinstance(value, dict) else None
        if type(installation) is not int or installation <= 0 or account != org:
            raise ValueError()
        body = {'permissions': perms}
        if repositories is not None:
            body['repositories'] = repositories
        stage, kind, status = 'token', 'transport', None
        status, raw = request('api.github.com', '/app/installations/' + str(installation) + '/access_tokens',
                              headers, 65536, method='POST', body=json.dumps(body).encode())
        kind = 'http'
        if status != 201:
            raise ValueError()
        kind = 'response'
        value = json.loads(raw)
        result = value.get('token') if isinstance(value, dict) else None
        if not isinstance(result, str) or not 20 <= len(result) <= 512:
            raise ValueError()
        return result
    except AppTokenError:
        raise
    except Exception:
        _installation_diagnostic(stage, kind, status)
        raise AppTokenError('installation') from None


def installation_token_sjalv(app_id, key_pem, *, permissions=None, request=bounded_request,
                             sign=_sign_with_openssl, now=None):
    """211: a token for exactly Carneteg/Project-Zeus, valid for at most one hour.

    The installation is looked up through the repository (/repos/Carneteg/Project-Zeus/installation), so the
    token can never reach another repository of the account. The permissions are a subset of
    SJALV_PERMISSIONS; checks, statuses and metadata can only be read."""
    perms = dict(permissions or SJALV_PERMISSIONS)
    if not perms or any(k not in SJALV_PERMISSIONS or v not in ('read', 'write')
                        or (SJALV_PERMISSIONS[k] == 'read' and v != 'read') for k, v in perms.items()):
        raise AppTokenError('permissions')
    token = app_jwt(app_id, key_pem, now=now, sign=sign)
    headers = {'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json',
               'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'Zeus-byggare',
               'Content-Type': 'application/json'}
    try:
        status, raw = _lookup(request, '/repos/' + SJALV_OWNER + '/' + SJALV_REPO + '/installation', headers)
        value = json.loads(raw)
        installation = value.get('id') if isinstance(value, dict) else None
        account = (value.get('account') or {}).get('login') if isinstance(value, dict) else None
        if status != 200 or type(installation) is not int or installation <= 0 or account != SJALV_OWNER:
            raise ValueError()
        body = {'permissions': perms, 'repositories': [SJALV_REPO]}
        status, raw = request('api.github.com', '/app/installations/' + str(installation) + '/access_tokens',
                              headers, 65536, method='POST', body=json.dumps(body).encode())
        value = json.loads(raw)
        result = value.get('token') if isinstance(value, dict) else None
        if status != 201 or not isinstance(result, str) or not 20 <= len(result) <= 512:
            raise ValueError()
        return result
    except AppTokenError:
        raise
    except Exception:
        raise AppTokenError('installation') from None


# 237: ett befintligt repo som ägaren har importerat som projekt (till exempel Carneteg/Mingle). Bara läsning:
# provisioneringen verifierar åtkomsten och läser underlaget; den skapar, seedar eller skriver aldrig i repot.
IMPORT_READ_PERMISSIONS = {'contents': 'read', 'metadata': 'read'}
# 240: byggvägen för ett importerat repo (cloud/projektpr.py). Som mest Contents och Pull requests för att pusha
# grenen zeus/<order> och öppna PR:en, och läsning av projektets CI. Aldrig Administration eller Workflows (en push
# som rör .github/workflows nekas då av GitHub). Att merga i ett importerat repo gör ägaren (240: aldrig automatiskt).
IMPORT_BUILD_PERMISSIONS = {'contents': 'write', 'pull_requests': 'write', 'checks': 'read',
                            'statuses': 'read', 'metadata': 'read'}
REPO_NAME = re.compile(r'[A-Za-z0-9._-]{1,100}')


def installation_token_import(owner, repo, app_id, key_pem, *, permissions=None, request=bounded_request,
                              sign=_sign_with_openssl, now=None):
    """237: a token for exactly one imported repository, valid for at most one hour; read-only by default.

    The installation is looked up through the repository itself (/repos/<owner>/<repo>/installation), so the
    app must be installed on that repository; the token is limited to it. Without permissions it is Contents and
    Metadata read (237: verification and reading). 240: the build lane passes a subset of IMPORT_BUILD_PERMISSIONS;
    checks, statuses and metadata can only be read, and Administration and Workflows are never granted.
    Zeus own repositories never go this way (the self-build lane has installation_token_sjalv)."""
    perms = dict(permissions or IMPORT_READ_PERMISSIONS)
    if not perms or any(k not in IMPORT_BUILD_PERMISSIONS or v not in ('read', 'write')
                        or (IMPORT_BUILD_PERMISSIONS[k] == 'read' and v != 'read') for k, v in perms.items()):
        raise AppTokenError('permissions')
    if (not isinstance(owner, str) or not ORG.fullmatch(owner) or not isinstance(repo, str)
            or not REPO_NAME.fullmatch(repo) or repo in ('.', '..')
            or (owner.lower(), repo.lower()) in (('carneteg', 'project-zeus'), ('carneteg', 'zeus-produkter'))):
        raise AppTokenError('repository')
    token = app_jwt(app_id, key_pem, now=now, sign=sign)
    headers = {'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json',
               'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'Zeus-byggare',
               'Content-Type': 'application/json'}
    try:
        status, raw = _lookup(request, '/repos/' + owner + '/' + repo + '/installation', headers)
        if status == 404:
            # 237: the app is not installed on this repository (GitHub also answers 404 for a private repository
            # the app cannot see). A distinct, visible reason instead of a generic credentials failure.
            raise AppTokenError('not_installed')
        value = json.loads(raw)
        installation = value.get('id') if isinstance(value, dict) else None
        account = (value.get('account') or {}).get('login') if isinstance(value, dict) else None
        if (status != 200 or type(installation) is not int or installation <= 0
                or not isinstance(account, str) or account.lower() != owner.lower()):
            raise ValueError()
        body = {'permissions': perms, 'repositories': [repo]}
        status, raw = request('api.github.com', '/app/installations/' + str(installation) + '/access_tokens',
                              headers, 65536, method='POST', body=json.dumps(body).encode())
        value = json.loads(raw)
        result = value.get('token') if isinstance(value, dict) else None
        if status != 201 or not isinstance(result, str) or not 20 <= len(result) <= 512:
            raise ValueError()
        return result
    except AppTokenError:
        raise
    except Exception:
        raise AppTokenError('installation') from None


def _revoke_request(headers):
    """Exactly one operation: DELETE /installation/token, which revokes the token in the header itself."""
    return _bounded_request('api.github.com', '/installation/token', headers, 4096, method='DELETE',
                            body=None, methods=('DELETE',))


def revoke_installation_token(token, *, request=_revoke_request):
    """Revoke an installation token before it expires. True when GitHub confirms (204).

    Never raises and never returns or logs the token or a provider message: the caller calls this in
    finally, where an exception would hide the publication's own outcome. A failed revocation still
    expires within the hour."""
    if not isinstance(token, str) or not token:
        return False
    try:
        status, _ = request({'Authorization': 'token ' + token, 'Accept': 'application/vnd.github+json',
                             'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'Zeus-byggare'})
        return status == 204
    except Exception:
        return False
