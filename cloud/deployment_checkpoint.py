"""Checkpoint orchestration ports; NOT a database implementation or entry point.

read(identity, worker) must atomically check the current lease/owner and return
trusted build identity/configuration and its immutable pin. save(identity,
worker, fence, pin) must CAS under that same lease, return the winning binding,
and never replace an existing pin. Both ports are control-plane code, never
artifacts. No RPC names are invented here. A durable backend is still required.
"""
import re

from cloud.deployment_lookup import PIN_FIELDS, _canonical_url
from cloud.preview_flow import _uuid
from cloud.preview_register import register_published
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected, _json

IDENTITY = {'build_id', 'task_id', 'run_id', 'run_attempt'}
RECORD = {'identity', 'fence', 'trusted', 'publication', 'binding', 'pin'}
BINDING = {'task_id', 'commit', 'ref', 'team_id', 'project_id',
           'repo_id', 'root_directory'}


def _pin(value, binding):
    try:
        pin = _json(value, 4096)
        if (set(pin) != PIN_FIELDS
                or any(pin[k] != binding[k] for k in
                       ('task_id', 'commit', 'ref', 'team_id', 'project_id'))
                or not isinstance(pin['deployment_id'], str)
                or not re.fullmatch(r'dpl_[A-Za-z0-9]+', pin['deployment_id'])
                or not isinstance(pin['url'], str)
                or not pin['url'].startswith('https://')):
            raise ValueError()
        host = pin['url'][8:]
        if _canonical_url(host) != pin['url'] or pin['allowed_hosts'] != [host]:
            raise ValueError()
        return pin
    except Exception:
        raise PublicationPending('Deployment checkpoint pin invalid') from None


def register_checkpointed(*, identity, worker_id, read, save, lookup, observer, rpc):
    """Read -> discover -> CAS -> reread winner -> revalidate -> register.

    lookup(binding, pinned) returns independently checked deployment metadata.
    observer(pin) creates the credential-separated observer for that exact pin.
    A lost save ACK causes ONE authoritative reread, never a blind retry. A
    process restart uses the same original identity, including run/attempt.
    Registration remains separate from verification and project completion.
    """
    identity = _json(identity, 4096)
    if (set(identity) != IDENTITY or not _uuid(identity.get('build_id'))
            or not _uuid(identity.get('task_id')) or not _uuid(worker_id)
            or any(type(identity.get(k)) is not int or identity[k] <= 0
                   for k in ('run_id', 'run_attempt'))):
        raise PublicationRejected('Deployment checkpoint identity invalid')

    def call(port, *args):
        try:
            return port(*args)
        except DatabaseDenied:
            raise PublicationRejected('Deployment checkpoint ownership denied') from None
        except Exception:
            raise PublicationPending('Deployment checkpoint response unavailable') from None

    def load():
        try:
            record = _json(call(read, dict(identity), worker_id), 16000)
            trusted = record['trusted']
            publication = record['publication']
            binding = record['binding']
            if (set(record) != RECORD or record['identity'] != identity
                    or type(record['fence']) is not int or record['fence'] <= 0
                    or not isinstance(record['identity'], dict)
                    or any(type(record['identity'].get(k)) is not int
                           for k in ('run_id', 'run_attempt'))
                    or not isinstance(trusted, dict) or not isinstance(publication, dict)
                    or any(type(trusted.get(k)) is not int
                           for k in ('run_id', 'run_attempt'))
                    or not isinstance(binding, dict) or set(binding) != BINDING
                    or any(trusted.get(k) != identity[k] for k in
                           ('task_id', 'run_id', 'run_attempt'))
                    or not isinstance(trusted.get('commit_sha'), str)
                    or not re.fullmatch(r'[0-9a-f]{40}', trusted['commit_sha'])):
                raise ValueError()
            if trusted.get('typ') == 'projekt':
                slug = trusted.get('projekt_slug')
                if not isinstance(slug, str) or not re.fullmatch(r'[a-z0-9][a-z0-9-]{2,29}', slug):
                    raise ValueError()
                ref = 'zeus/p-' + slug + '-' + str(identity['run_id'])
            elif trusted.get('typ') == 'zeus':
                ref = 'zeus/b-' + identity['task_id'][:8] + '-' + str(identity['run_id'])
            else:
                raise ValueError()
            if (publication != {'steg': 'publicerad', 'commit': trusted['commit_sha'], 'ref': ref}
                    or binding['task_id'] != identity['task_id']
                    or binding['commit'] != trusted['commit_sha'] or binding['ref'] != ref):
                raise ValueError()
            if record['pin'] is not None:
                record['pin'] = _pin(record['pin'], binding)
            return record
        except (PublicationRejected, PublicationPending):
            raise
        except Exception:
            raise PublicationPending('Trusted deployment checkpoint record invalid') from None

    def discover(record, pin):
        try:
            # Detached arguments: a port cannot mutate the authoritative record.
            args = _json({'binding': record['binding'], 'pin': pin}, 8192)
            result = lookup(args['binding'], args['pin'])
            return _pin(result, record['binding'])
        except Exception:
            raise PublicationPending('Checkpoint deployment metadata unavailable') from None

    record = load()
    if record['pin'] is None:
        candidate = discover(record, None)
        # The save response is never authority. Even a successful CAS can lose
        # to another writer; a lost response may already have committed.
        try:
            call(save, dict(identity), worker_id, record['fence'], candidate)
        except PublicationRejected:
            raise
        except PublicationPending:
            pass
        winner = load()
        if (any(winner[k] != record[k] for k in
                ('identity', 'fence', 'trusted', 'publication', 'binding'))
                or winner['pin'] is None):
            raise PublicationPending('Deployment checkpoint save not confirmed under current owner')
        record = winner
    pin = record['pin']
    checked = discover(record, pin)
    if checked != pin:
        raise PublicationPending('Pinned deployment changed; no replacement permitted')
    try:
        observe = observer(_json(pin, 4096))
    except Exception:
        raise PublicationPending('Pinned deployment observer unavailable') from None
    return register_published(trusted=record['trusted'], publication=record['publication'],
        worker_id=worker_id, resolve=lambda *_: pin, observe=observe, rpc=rpc)
