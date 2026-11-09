"""Trusted live composition; never imports or executes generated build files.

Run only from reviewed main in a credential-separated publisher/verifier job.
The existing build flag is deliberately NOT changed by this module.
"""
import argparse
import contextlib
import json
import os
import sys

from cloud import github_app

from cloud.pipeline import publication_inputs, preview_stage
from cloud.publication_pipeline import publish_and_register
from cloud.recover_preview import recover_one
from cloud.rpc_http import CloudRPC
from cloud.trusted_ports import TrustedPorts
from cloud.publish_validate import PublicationRejected
from cloud.publish_flow import PublicationPending, DatabaseDenied
from cloud.vercel_keys import VercelKeys


def publish_live(*, repos, artifact, results, source_run, source_attempt,
                 worker_id, owner_run, owner_attempt, rpc, git_tokens, vercel_token,
                 publish_operation=publish_and_register):
    ports = TrustedPorts(rpc)
    manifest, test_result, trusted = publication_inputs(artifact=artifact, results=results,
        run_id=source_run, run_attempt=source_attempt, worker_id=worker_id, load_snapshot=ports.snapshot)
    # Both the repository choice and immutable build ID come from the DB read.
    typ = trusted['typ']
    access = git_tokens.get(typ)
    if typ not in repos or not repos[typ] or not access:
        raise PublicationPending('Trusted repository access is not configured')
    identity = {key: trusted[key] for key in ('build_id', 'task_id', 'run_id', 'run_attempt')}

    def run(git_token):
        return publish_operation(repo=repos[typ], bundle=os.path.join(artifact, 'bygge.bundle'),
            manifest=manifest, test_result=test_result, trusted=trusted, identity=identity,
            worker_id=worker_id, owner_run_id=owner_run, owner_attempt=owner_attempt,
            rpc=rpc, git_token=git_token, vercel_token=vercel_token)
    if callable(access):
        # 'zeus': a short-lived app token, issued only once the DB has chosen the type, revoked after.
        with access() as git_token:
            return run(git_token)
    return run(access)


@contextlib.contextmanager
def zeus_app_token(env, *, issue=None, revoke=None):
    """Installation token of the app Zeus byggare for exactly Carneteg/Project-Zeus.

    Contents write and Metadata read only: enough to push a new branch, never Workflows, so GitHub
    itself refuses a push that touches .github/workflows (cloud/publish_validate.py already rejects
    hidden paths). Missing app id or key, or a refused issuance, is PublicationPending as before.
    Revocation is attempted in finally; failure emits a fixed warning and the token expires within an hour. The token never appears in an error."""
    issue = issue or github_app.installation_token_sjalv
    revoke = revoke or github_app.revoke_installation_token
    app_id = (env.get('ZEUS_BYGGARE_APP_ID') or '').strip()
    key = env.get('ZEUS_BYGGARE_APP_KEY') or ''
    if not app_id or not key.strip():
        raise PublicationPending('Trusted repository access is not configured')
    try:
        token = issue(app_id, key, permissions=dict(github_app.LIVE_PUSH_PERMISSIONS))
    except Exception:
        raise PublicationPending('Zeus app token unavailable') from None
    try:
        yield token
    finally:
        if not revoke(token):
            print(json.dumps({'warning': 'Zeus app token revocation not confirmed; it expires within the hour'}),
                  file=sys.stderr)


def verify_live(*, worker_id, run_id, rpc, vercel_token):
    ports = TrustedPorts(rpc)
    return preview_stage(worker_id=worker_id, run_id=run_id, rpc=rpc,
                         load_binding=ports.binding, vercel_token=vercel_token)


def _required(env, name):
    value = env.get(name, '').strip()
    if not value:
        raise PublicationRejected('Missing trusted setting: ' + name)
    return value


def workflow_identity(env):
    if (env.get('GITHUB_REPOSITORY') != 'Carneteg/Project-Zeus'
            or env.get('GITHUB_REF') != 'refs/heads/main'):
        raise PublicationRejected('Live pipeline requires Zeus main workflow')
    try:
        raw_run, raw_attempt = _required(env, 'GITHUB_RUN_ID'), _required(env, 'GITHUB_RUN_ATTEMPT')
        if not raw_run.isdigit() or not raw_attempt.isdigit():
            raise ValueError()
        run, attempt = int(raw_run), int(raw_attempt)
        if run <= 0 or attempt != 1:
            raise ValueError()
        return run, attempt
    except ValueError:
        raise PublicationRejected('Trusted workflow identity invalid') from None


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('operation', choices=('publish', 'recover', 'verify'))
    parser.add_argument('--artifact')
    parser.add_argument('--results')
    parser.add_argument('--zeus-repo')
    parser.add_argument('--products-repo')
    args = parser.parse_args(argv)
    try:
        run, attempt = workflow_identity(os.environ)
        from cloud_runtime import EXECUTION_APPROVED, SPLIT_BUILD_READY
        # Recovery and verification also write delivery state, so all live
        # operations share the reviewed activation gate, before credentials.
        if not EXECUTION_APPROVED or not SPLIT_BUILD_READY:
            raise PublicationRejected('Separated build activation is not approved in code')
        # Explicitly provisioned workflow setting, never taken from the package.
        worker = _required(os.environ, 'ZEUS_WORKER_ID')
        rpc = CloudRPC(api_key=_required(os.environ, 'SUPABASE_SERVICE_ROLE_KEY'))
        keys = VercelKeys(rpc=rpc, worker_id=worker, owner_run_id=run, owner_attempt=attempt)
        if args.operation == 'publish':
            if not args.artifact or not args.results or not args.zeus_repo:
                raise PublicationRejected('Publication paths missing')
            result = publish_live(repos={'zeus': args.zeus_repo, 'projekt': args.products_repo},
                artifact=args.artifact, results=args.results, source_run=run, source_attempt=attempt,
                worker_id=worker, owner_run=run, owner_attempt=attempt, rpc=rpc,
                git_tokens={'zeus': lambda: zeus_app_token(os.environ),
                            'projekt': os.environ.get('ZEUS_PRODUKTER_TOKEN')}, vercel_token=keys.deployment)
        elif args.operation == 'recover':
            result = recover_one(worker_id=worker, owner_run_id=run, owner_attempt=attempt,
                                 rpc=rpc, vercel_token=keys.deployment)
        else:
            result = {'stage': 'preview_checked', 'results': verify_live(worker_id=worker,
                      run_id=run, rpc=rpc, vercel_token=keys.preview)}
        print(json.dumps(result, ensure_ascii=True))
        return 0
    except (PublicationPending, DatabaseDenied, PublicationRejected) as error:
        # No arbitrary exception text: provider responses can contain secrets.
        state = 'pending' if isinstance(error, PublicationPending) else 'blocked'
        print(json.dumps({'stage': state, 'reason': 'Trusted pipeline gate or configuration unavailable'}))
        return 75 if state == 'pending' else 1
    except Exception:
        print(json.dumps({'stage': 'pending', 'reason': 'Trusted pipeline outcome unavailable'}))
        return 75


if __name__ == '__main__':
    raise SystemExit(main())
