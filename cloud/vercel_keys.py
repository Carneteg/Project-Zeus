"""Migration 141's lease-bound Vercel credential ports; no token cache.

Use only in the trusted publisher/verifier after checkpoint or preview lease.
There is no provider selector, arbitrary Vault lookup or environment export.
"""
from cloud.deployment_checkpoint import IDENTITY
from cloud.preview_flow import _uuid
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected


class VercelKeys:
    def __init__(self, *, rpc, worker_id, owner_run_id, owner_attempt):
        if (not callable(rpc) or not _uuid(worker_id)
                or type(owner_run_id) is not int or owner_run_id <= 0
                or type(owner_attempt) is not int or not 1 <= owner_attempt <= 100):
            raise PublicationRejected('Invalid Vercel credential owner')
        self.rpc, self.worker = rpc, worker_id
        self.run, self.attempt = owner_run_id, owner_attempt

    def _read(self, name, args):
        try:
            token = self.rpc(name, args)
            if (not isinstance(token, str) or not 1 <= len(token) <= 8192
                    or any(ord(c) <= 32 or ord(c) >= 127 for c in token)):
                raise ValueError()
            return token
        except DatabaseDenied:
            raise PublicationRejected('Vercel credential lease denied') from None
        except Exception:
            raise PublicationPending('Vercel credential unavailable under current lease') from None

    def deployment(self, *, identity, fence):
        if (not isinstance(identity, dict) or set(identity) != IDENTITY
                or not all(_uuid(identity.get(k)) for k in ('build_id', 'task_id'))
                or type(identity.get('run_id')) is not int or identity['run_id'] <= 0
                or type(identity.get('run_attempt')) is not int
                or not 1 <= identity['run_attempt'] <= 100
                or type(fence) is not int or fence <= 0):
            raise PublicationRejected('Invalid deployment credential identity')
        return self._read('zeus_moln_vercel_nyckel_publicera', {
            'p_bygge':identity['build_id'], 'p_task':identity['task_id'],
            'p_worker':self.worker, 'p_run_id':identity['run_id'],
            'p_run_attempt':identity['run_attempt'], 'p_owner_run_id':self.run,
            'p_owner_attempt':self.attempt, 'p_fence':fence})

    def preview(self, *, preview):
        if (not isinstance(preview, dict)
                or not all(_uuid(preview.get(k)) for k in ('preview_id', 'task_id'))):
            raise PublicationRejected('Invalid preview credential identity')
        return self._read('zeus_moln_vercel_nyckel_verifiera', {
            'p_preview':preview['preview_id'], 'p_task':preview['task_id'],
            'p_worker':self.worker, 'p_run_id':self.run})
