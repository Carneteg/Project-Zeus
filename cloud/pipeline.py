"""Trusted job composition. Snapshot/binding ports MUST be control-plane reads.

No credentials, environment reads, generated imports, shell or task-completion
writes here. Live entry points await the independently reviewed snapshot port.
Artifacts locate a build; the database decides its identity and policy.
"""
import os
from pathlib import Path
import stat

from cloud.publish_validate import PublicationRejected, _json, _identity
from cloud.publish_flow import publish, PublicationPending, DatabaseDenied
from cloud.preview_flow import verify_ready, _uuid
from cloud.preview_http import VercelObserver, bounded_get
from cloud.deployment_lookup import PIN_FIELDS
from cloud.sandlada_granskning import validate_mutation, validate_visual


def read_object(path, limit):
    """Fixed-name, bounded regular-file read, including symlinked parents."""
    path = Path(path).absolute()
    if any(p.is_symlink() for p in (path, *path.parents)):
        raise PublicationRejected('Artifact path contains a link')
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | getattr(os, 'O_NOFOLLOW', 0))
        with os.fdopen(fd, 'rb') as source:
            if not stat.S_ISREG(os.fstat(source.fileno()).st_mode):
                raise ValueError()
            raw = source.read(limit + 1)
        return _json(raw, limit)
    except Exception:
        raise PublicationRejected('Artifact object unavailable or invalid') from None


def _port(call, *args):
    try:
        return call(*args)
    except DatabaseDenied:
        raise PublicationRejected('Control-plane access denied') from None
    except PublicationRejected:
        raise PublicationRejected('Control-plane request rejected') from None
    except PublicationPending:
        raise PublicationPending('Control-plane response unavailable') from None
    except Exception:
        raise PublicationPending('Control-plane response unavailable') from None


def publication_inputs(*, artifact, results, run_id, run_attempt, worker_id, load_snapshot):
    """One workflow's package -> tests -> fresh DB snapshot -> publisher.

    run/attempt are immutable workflow inputs, not values taken from artifacts.
    load_snapshot(task, worker, run, attempt) supplies authority. make_remote
    receives a detached, validated snapshot and creates the fixed-repo adapter.
    """
    if (not _uuid(worker_id) or type(run_id) is not int or run_id <= 0
            or type(run_attempt) is not int or not 1 <= run_attempt <= 100):
        raise PublicationRejected('Invalid trusted workflow identity')
    manifest = read_object(Path(artifact) / 'bygge.json', 4096)
    if (not _uuid(manifest.get('task_id')) or type(manifest.get('run_id')) is not int
            or type(manifest.get('run_attempt')) is not int
            or (manifest['run_id'], manifest['run_attempt']) != (run_id, run_attempt)):
        raise PublicationRejected('Artifact belongs to a different workflow')
    trusted = _json(_port(load_snapshot, manifest['task_id'], worker_id, run_id, run_attempt), 16000)
    _identity(trusted, manifest)
    if trusted['run_id'] != run_id or trusted['run_attempt'] != run_attempt:
        raise PublicationRejected('Snapshot belongs to a different workflow')
    if trusted['typ'] == 'zeus':
        paths = trusted.get('allowed_paths')
        if (not isinstance(paths, list) or not paths or len(paths) > 1000
                or any(not isinstance(p, str) or not p or len(p) > 240 for p in paths)
                or len(paths) != len(set(paths))):
            raise PublicationRejected('Owner-reviewed Zeus file policy missing')
    result = read_object(Path(results) / 'test-resultat.json', 32000)
    review = read_object(Path(results) / 'quality-envelope.json', 64000)
    # Test-job envelope pins both quality signals to the same build. This is
    # still untrusted data, never permission to publish or evidence of safety.
    if set(review) != {'commit', 'checks'} or review['commit'] != trusted['commit_sha']:
        raise PublicationRejected('Quality review belongs to another commit')
    checks = review['checks']
    if not isinstance(checks, dict) or set(checks) - {'mutation', 'visuell'}:
        raise PublicationRejected('Unknown quality review fields')
    try:
        mutation = validate_mutation(checks['mutation'])
        if mutation['ok'] is not True or mutation['ej_korda']:
            raise ValueError()
        if trusted['typ'] == 'projekt':
            visual = validate_visual(checks['visuell'])
            if visual['ok'] is not True or set(visual['vyer']) != {'desktop', 'mobil'}:
                raise ValueError()
    except Exception:
        raise PublicationRejected('Required quality review is missing or red') from None
    return manifest, result, trusted


def publish_stage(*, repo, artifact, results, run_id, run_attempt, worker_id,
                  load_snapshot, rpc, make_remote):
    manifest, result, trusted = publication_inputs(artifact=artifact, results=results,
        run_id=run_id, run_attempt=run_attempt, worker_id=worker_id, load_snapshot=load_snapshot)
    remote = _port(make_remote, _json(trusted, 16000))
    receipt = publish(repo, Path(artifact) / 'bygge.bundle', manifest, result, trusted,
                      worker_id=worker_id, rpc=rpc, remote=remote)
    return {'stage': 'published', **receipt}


def preview_stage(*, worker_id, run_id, rpc, load_binding, vercel_token, get=bounded_get):
    """Lease -> immutable DB pin -> authenticated metadata -> product HTTP.

    load_binding(preview, task, worker, verifier_run) must check the current preview
    lease and read its frozen deployment pin, never mutable target settings.
    verify_ready alone submits evidence; this function never marks completed.
    """
    observers = {}

    def resolve(row):
        binding = _json(_port(load_binding, row['preview_id'], row['task_id'], worker_id, run_id), 8192)
        if any(type(binding.get(key)) is not type(row[key]) or binding[key] != row[key]
               for key in ('preview_id', 'task_id', 'commit_sha', 'url', 'forsok')):
            raise PublicationRejected('Preview lease binding mismatch')
        pin = binding.get('pin')
        if (not isinstance(pin, dict) or set(pin) != PIN_FIELDS
                or pin['task_id'] != row['task_id'] or pin['commit'] != row['commit_sha']
                or pin['url'] != row['url']):
            raise PublicationRejected('Preview binding identity mismatch')
        if pin['url'] in observers:
            raise PublicationRejected('Preview binding collision')
        token = vercel_token(preview=dict(row)) if callable(vercel_token) else vercel_token
        observers[pin['url']] = VercelObserver(token=token, team_id=pin['team_id'],
                                              bindings={pin['url']: pin['deployment_id']}, get=get)
        return {'project_id': pin['project_id'], 'allowed_hosts': pin['allowed_hosts']}

    return verify_ready(worker_id=worker_id, run_id=run_id, rpc=rpc, resolve_lease=resolve,
                        observe=lambda url: observers[url](url))
