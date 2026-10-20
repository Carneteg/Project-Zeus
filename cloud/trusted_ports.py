"""Exact read ports for migration 137. No table grants, retries or cache."""
from datetime import datetime
import re

from cloud.preview_flow import _uuid
from cloud.publish_validate import PublicationRejected, _json, _identity, IDENTITY

SNAPSHOT = {'build_id', 'task_id', 'run_id', 'run_attempt', 'worker_id', 'steg',
            'paket_sha256', 'bas_sha', 'commit_sha', 'typ', 'mal_ref', 'utgar_at'}
BINDING = {'preview_id', 'task_id', 'build_id', 'run_id', 'run_attempt', 'commit_sha',
           'url', 'forsok', 'lease_until', 'pin'}


def timestamp(value):
    try:
        return isinstance(value, str) and datetime.fromisoformat(value.replace('Z', '+00:00')).tzinfo is not None
    except ValueError:
        return False


class TrustedPorts:
    def __init__(self, rpc):
        if not callable(rpc):
            raise PublicationRejected('Trusted read transport invalid')
        self.rpc = rpc

    def snapshot(self, task, worker, run, attempt):
        if (not _uuid(task) or not _uuid(worker) or type(run) is not int or run <= 0
                or type(attempt) is not int or not 1 <= attempt <= 100):
            raise PublicationRejected('Trusted snapshot identity invalid')
        value = _json(self.rpc('zeus_moln_publicering_snapshot', {
            'p_task': task, 'p_worker': worker, 'p_run_id': run, 'p_run_attempt': attempt}), 16000)
        fields = SNAPSHOT | ({'projekt_slug'} if value.get('typ') == 'projekt' else {'allowed_paths'})
        if (set(value) != fields or value.get('task_id') != task or value.get('worker_id') != worker
                or not _uuid(value.get('build_id')) or type(value.get('run_id')) is not int
                or type(value.get('run_attempt')) is not int
                or (value['run_id'], value['run_attempt']) != (run, attempt)
                or value.get('steg') not in ('parkerad','publicerar','pushar','oklar','publicerad')
                or not timestamp(value.get('utgar_at'))):
            raise PublicationRejected('Trusted snapshot response invalid')
        manifest = {'schema': 1, **{key: value.get(key) for key in IDENTITY}}
        if value['typ'] == 'projekt':
            manifest['projekt_slug'] = value.get('projekt_slug')
        try:
            _identity(value, manifest)
        except (TypeError, ValueError, PublicationRejected):
            raise PublicationRejected('Trusted snapshot identity invalid') from None
        if value['typ'] == 'projekt':
            ref = 'zeus/p-' + value['projekt_slug'] + '-' + str(run)
        else:
            paths = value.get('allowed_paths')
            if (not isinstance(paths, list) or not 1 <= len(paths) <= 200
                    or any(not isinstance(p, str) or not p or len(p) > 240 for p in paths)
                    or len(paths) != len(set(paths))):
                raise PublicationRejected('Trusted owner path policy invalid')
            ref = 'zeus/b-' + task[:8] + '-' + str(run)
        if value['mal_ref'] != ref:
            raise PublicationRejected('Trusted publication target mismatch')
        return value

    def binding(self, preview, task, worker, verifier_run):
        if (not all(_uuid(x) for x in (preview, task, worker))
                or type(verifier_run) is not int or verifier_run <= 0):
            raise PublicationRejected('Trusted preview identity invalid')
        value = _json(self.rpc('zeus_moln_preview_bindning', {'p_preview': preview,
            'p_task': task, 'p_worker': worker, 'p_run_id': verifier_run}), 8192)
        if (set(value) != BINDING or value.get('preview_id') != preview or value.get('task_id') != task
                or not _uuid(value.get('build_id')) or not timestamp(value.get('lease_until'))
                or any(type(value.get(k)) is not int or value[k] <= 0
                       for k in ('run_id', 'run_attempt', 'forsok'))
                or value['run_attempt'] > 100 or not isinstance(value.get('commit_sha'), str)
                or not re.fullmatch('[0-9a-f]{40}', value['commit_sha'])):
            raise PublicationRejected('Trusted preview response invalid')
        return value
