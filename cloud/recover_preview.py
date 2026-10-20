"""Trusted recovery composition: durable queue -> pin -> preview registration.

Not a CLI or workflow activation. All credentials/transports must be supplied
by a reviewed infrastructure job; no environment, artifact or product file is
read here. Registration is not verification or completed project delivery.
"""
from cloud.checkpoint_rpc import DeploymentCheckpointPorts
from cloud.deployment_checkpoint import register_checkpointed
from cloud.deployment_lookup import DeploymentLookup
from cloud.preview_http import VercelObserver, bounded_get
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected, _json


def recover_one(*, worker_id, owner_run_id, owner_attempt, rpc, vercel_token, get=bounded_get):
    ports = DeploymentCheckpointPorts(rpc=rpc, owner_run_id=owner_run_id, owner_attempt=owner_attempt)
    try:
        rows = _json({'rows': ports.recover(worker_id)}, 8192)['rows']
    except DatabaseDenied:
        raise PublicationRejected('Database rejected deployment recovery') from None
    except PublicationRejected:
        raise
    except Exception:
        raise PublicationPending('Deployment recovery queue unavailable') from None
    if not isinstance(rows, list) or len(rows) > 1:
        raise PublicationPending('Deployment recovery queue invalid')
    if not rows:
        return {'status': 'idle'}

    def lookup(binding, pinned):
        client = DeploymentLookup(token=vercel_token, binding=binding, pinned=pinned, get=get)
        return client(binding['task_id'], binding['commit'], binding['ref'])

    def observer(pin):
        return VercelObserver(token=vercel_token, team_id=pin['team_id'],
            bindings={pin['url']: pin['deployment_id']}, get=get)

    result = register_checkpointed(identity=rows[0], worker_id=worker_id,
        read=ports.read, save=ports.save, lookup=lookup, observer=observer, rpc=rpc)
    return {'stage': 'registered', **result}
