"""Trusted composition from validated bundle to durable preview registration.

Not a CLI, identity loader, workflow or activation. The infrastructure caller
must obtain identity and policy from the control plane and authenticate the
artifact's producing test job before calling. Artifact data is never authority.
No product code, tests or dependencies execute in this credential-bearing path.
"""
from cloud.checkpoint_rpc import DeploymentCheckpointPorts
from cloud.deployment_checkpoint import IDENTITY as BUILD_IDENTITY, register_checkpointed
from cloud.deployment_lookup import DeploymentLookup
from cloud.git_remote import GitRemote, bounded_git
from cloud.preview_flow import _uuid
from cloud.preview_http import VercelObserver, bounded_get
from cloud.publish_flow import PublicationPending, publish
from cloud.publish_validate import IDENTITY, PublicationRejected, _identity, _json


def publish_and_register(*, repo, bundle, manifest, test_result, trusted, identity,
                         worker_id, owner_run_id, owner_attempt, rpc, git_token,
                         vercel_token, git_run=bounded_git, get=bounded_get):
    """Publish/reconcile -> DB receipt -> fenced pin -> preview registration.

    Original build identity and current owner identity are separate. A restart
    can reconcile a committed push without sending it again. Registration can
    later be recovered independently with recover_one if this process dies.
    The returned stage is never project completion or preview verification.
    """
    trusted = _json(trusted, 16000)
    identity = _json(identity, 4096)
    if (set(identity) != BUILD_IDENTITY or not _uuid(identity.get('build_id'))
            or not _uuid(identity.get('task_id')) or not _uuid(worker_id)
            or any(type(identity.get(k)) is not int or identity[k] <= 0
                   for k in ('run_id', 'run_attempt'))
            or any(trusted.get(k) != identity[k]
                   for k in ('task_id', 'run_id', 'run_attempt'))):
        raise PublicationRejected('Publication pipeline build identity invalid')
    expected_manifest = {'schema': 1, **{k: trusted.get(k) for k in IDENTITY}}
    if trusted.get('typ') == 'projekt':
        expected_manifest['projekt_slug'] = trusted.get('projekt_slug')
    _identity(trusted, expected_manifest)
    ports = DeploymentCheckpointPorts(rpc=rpc, owner_run_id=owner_run_id,
                                     owner_attempt=owner_attempt)
    ref = (('zeus/p-' + trusted['projekt_slug']) if trusted['typ'] == 'projekt'
           else ('zeus/b-' + trusted['task_id'][:8])) + '-' + str(identity['run_id'])
    remote = GitRemote(typ=trusted['typ'], expected_ref=ref, commit=trusted['commit_sha'],
        base_sha=trusted['bas_sha'], base_repo=repo, token=git_token, run=git_run)
    publication = publish(repo, bundle, manifest, test_result, trusted,
                          worker_id=worker_id, rpc=rpc, remote=remote)

    credential_record = {}

    def read(original, worker):
        record = _json(ports.read(original, worker), 16000)
        # The two controllers must refer to the SAME confirmed publication.
        # Never look up a different commit returned by a mismatched DB binding.
        expected = {k: trusted[k] for k in ('task_id', 'run_id', 'run_attempt',
                                           'commit_sha', 'typ')}
        if trusted['typ'] == 'projekt':
            expected['projekt_slug'] = trusted['projekt_slug']
        receipt = {k: publication[k] for k in ('steg', 'commit', 'ref')}
        if (record.get('trusted') != expected or record.get('publication') != receipt):
            raise PublicationPending('Publication and deployment checkpoint differ')
        credential_record.clear()
        credential_record.update(record)
        return record

    def token():
        # The orchestrator validates the record before invoking lookup/observer.
        # The DB independently rechecks the exact lease and fence on each read.
        return (vercel_token(identity=dict(identity), fence=credential_record.get('fence'))
                if callable(vercel_token) else vercel_token)

    def lookup(binding, pinned):
        client = DeploymentLookup(token=token(), binding=binding, pinned=pinned, get=get)
        return client(binding['task_id'], binding['commit'], binding['ref'])

    def observer(pin):
        return VercelObserver(token=token(), team_id=pin['team_id'],
            bindings={pin['url']: pin['deployment_id']}, get=get)

    registered = register_checkpointed(identity=identity, worker_id=worker_id,
        read=read, save=ports.save, lookup=lookup, observer=observer, rpc=rpc)
    return {'stage': 'preview_registered', 'commit': publication['commit'],
            'ref': publication['ref'], **registered}
