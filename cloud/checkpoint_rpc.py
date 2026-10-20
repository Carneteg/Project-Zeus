"""Ports for migration 136. No local cache, automatic retry or table access.

The current workflow identity is reviewed infrastructure input. It is distinct
from the original build identity passed to read/save after a process restart.
Instantiate only with the allowlisted CloudRPC transport in a trusted job.
"""
from cloud.deployment_checkpoint import IDENTITY
from cloud.publish_validate import PublicationRejected, _json
from cloud.preview_flow import _uuid


class DeploymentCheckpointPorts:
    def __init__(self, *, rpc, owner_run_id, owner_attempt):
        if (type(owner_run_id) is not int or owner_run_id <= 0
                or type(owner_attempt) is not int or not 1 <= owner_attempt <= 100
                or not callable(rpc)):
            raise PublicationRejected('Checkpoint current workflow identity invalid')
        self._rpc = rpc
        self._owner_run = owner_run_id
        self._owner_attempt = owner_attempt

    def _arguments(self, identity, worker_id):
        identity = _json(identity, 4096)
        if (set(identity) != IDENTITY or not _uuid(worker_id)
                or not _uuid(identity.get('task_id')) or not _uuid(identity.get('build_id'))
                or any(type(identity.get(k)) is not int or identity[k] <= 0
                       for k in ('run_id', 'run_attempt'))):
            raise PublicationRejected('Checkpoint original build identity invalid')
        return {'p_bygge': identity['build_id'], 'p_task': identity['task_id'],
                'p_worker': worker_id, 'p_run_id': identity['run_id'],
                'p_run_attempt': identity['run_attempt'], 'p_owner_run_id': self._owner_run,
                'p_owner_attempt': self._owner_attempt}

    def read(self, identity, worker_id):
        return self._rpc('zeus_moln_deployment_hamta', self._arguments(identity, worker_id))

    def save(self, identity, worker_id, fence, pin):
        if type(fence) is not int or fence <= 0:
            raise PublicationRejected('Checkpoint fence invalid')
        return self._rpc('zeus_moln_deployment_spara', {
            **self._arguments(identity, worker_id), 'p_fence': fence, 'p_pin': _json(pin, 4096)})

    def recover(self, worker_id):
        if not _uuid(worker_id):
            raise PublicationRejected('Checkpoint recovery worker invalid')
        # One candidate per pass; read acquires ownership. The queue is advisory.
        return self._rpc('zeus_moln_deployment_aterhamta', {'p_worker': worker_id, 'p_antal': 1})
