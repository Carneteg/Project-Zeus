"""Credential-free publisher orchestration, not a live publisher entry point.

Adapters are trusted code: rpc(name, args), remote.head(typ, ref) and
remote.push(typ, snapshot, commit, ref). head returns a full SHA or None;
push returns 'pushed', 'rejected' or 'unknown', never raw command output.
The remote adapter must import the provided snapshot without executing files,
use a fixed repository per typ and push only the exact ref without force.
No workflow or credentials are configured by this module.
"""
import hashlib
import os
from pathlib import Path
import stat
import tempfile

from cloud.publish_validate import (
    IDENTITY, MAX_BUNDLE, PublicationRejected, _identity, _json,
    validate_publication,
)


class PublicationPending(RuntimeError):
    """Unknown external outcome; preserve durable state for reconciliation."""


class DatabaseDenied(RuntimeError):
    """Trusted RPC adapter classified a zeus_spärr, not a transport failure."""


def _snapshot(source, destination, expected):
    flags = os.O_RDONLY | os.O_NONBLOCK | getattr(os, 'O_NOFOLLOW', 0)
    try:
        fd = os.open(source, flags)
        with os.fdopen(fd, 'rb') as src:
            if not stat.S_ISREG(os.fstat(src.fileno()).st_mode):
                raise PublicationRejected('Bundle must be a regular file')
            digest = hashlib.sha256()
            count = 0
            with open(destination, 'xb') as out:
                while chunk := src.read(65536):
                    count += len(chunk)
                    if count > MAX_BUNDLE:
                        raise PublicationRejected('Bundle exceeds size limit')
                    digest.update(chunk)
                    out.write(chunk)
        if digest.hexdigest() != expected:
            raise PublicationRejected('Bundle checksum mismatch')
        os.chmod(destination, 0o400)
    except OSError:
        raise PublicationRejected('Bundle snapshot unavailable') from None


def publish(repo, bundle, manifest, test_result, trusted, *, worker_id, rpc, remote):
    """Validate -> final DB gate -> push/reconcile -> durable publication receipt.

    trusted is a fresh trusted DB record plus project/policy lookup, NEVER an
    artifact. All IDENTITY fields and projekt_slug/allowed_paths come from there.
    The task is never marked completed: preview verification is a later stage.
    Transport errors are sanitized and remain pending, not guessed failures.
    """
    trusted = dict(trusted)
    identity_manifest = {'schema': 1, **{k: trusted.get(k) for k in IDENTITY}}
    if trusted.get('typ') == 'projekt':
        identity_manifest['projekt_slug'] = trusted.get('projekt_slug')
    _identity(trusted, identity_manifest)
    ref = ('zeus/p-' + trusted['projekt_slug'] if trusted['typ'] == 'projekt'
           else 'zeus/b-' + trusted['task_id'][:8]) + '-' + str(trusted['run_id'])
    commit = trusted['commit_sha']
    common = {'p_task': trusted['task_id'], 'p_worker': worker_id,
              'p_run_id': trusted['run_id'], 'p_run_attempt': trusted['run_attempt']}

    def call(suffix, **extra):
        try:
            data = rpc('zeus_moln_bygge_' + suffix, {**common, **extra})
            return _json(data, 32000)
        except DatabaseDenied:
            raise PublicationRejected('Database safety gate rejected publication') from None
        except Exception:
            raise PublicationPending('Database response unavailable; reconcile on retry') from None

    def head():
        try:
            sha = remote.head(trusted['typ'], ref)
        except Exception:
            raise PublicationPending('Remote outcome unknown; preserve publication state') from None
        if sha is not None and (not isinstance(sha, str) or len(sha) != 40
                                or any(c not in '0123456789abcdef' for c in sha)):
            raise PublicationPending('Invalid remote response; preserve publication state')
        return sha

    def finish(outcome, reason=None):
        args = {'p_utfall': outcome, 'p_kvitto': None, 'p_orsak': reason}
        if outcome == 'publicerad':
            args['p_kvitto'] = {'commit': commit, 'ref': ref}
        data = call('avsluta', **args)
        if data.get('steg') != outcome or type(data.get('ny')) is not bool:
            raise PublicationPending('Publication receipt not confirmed')
        if outcome == 'misslyckad':
            raise PublicationRejected(reason)
        return {'steg': 'publicerad', 'commit': commit, 'ref': ref,
                'preview_verifierad': False}

    def reconcile():
        actual = head()
        if actual == commit:
            return finish('publicerad')
        if actual is not None:
            return finish('misslyckad', 'Preview ref contains a different commit; no overwrite')
        return None

    def check_identity(data):
        if data.get('commit_sha') != commit or data.get('mal_ref') != ref:
            raise PublicationPending('Database publication identity mismatch; no push')

    acquired = call('hamta')
    if acquired.get('steg') == 'publicerad':
        # A previous receipt may have committed before its response was lost.
        # Confirm the remote and use the DB's idempotent receipt path.
        result = reconcile()
        if result:
            return result
        raise PublicationPending('Recorded publication not confirmed on remote')
    resuming = acquired.get('avstam') is True
    if resuming:
        check_identity(acquired)
        if acquired.get('steg') not in ('pushar', 'oklar'):
            raise PublicationPending('Invalid reconciliation state; no push')
        result = reconcile()
        if result:
            return result
        # Crash after the gate but before push: the DB can authorize one retry.
        # An expired/blocked push instead reaches a durable failure below.
    elif acquired.get('ok') is not True or acquired.get('steg') != 'publicerar':
        raise PublicationRejected('Database did not grant publication acquisition')
    if not resuming:
        for key in ('commit_sha', 'bas_sha', 'paket_sha256'):
            if acquired.get(key) != trusted[key]:
                raise PublicationPending('Database artifact identity mismatch; no push')

    with tempfile.TemporaryDirectory(prefix='zeus-publisher-') as tmp:
        snapshot = Path(tmp) / 'validated.bundle'
        try:
            _snapshot(bundle, snapshot, trusted['paket_sha256'])
            result_data = _json(test_result, 32000)
            receipt = validate_publication(repo, snapshot, manifest, result_data, trusted)
        except PublicationRejected:
            # No external action has occurred. Never persist the untrusted input
            # or an exception which might contain a credential from it.
            return finish('misslyckad', 'Artifact or test validation rejected before push')
        if receipt.get('mal_ref') != ref or receipt.get('validated') is not True:
            raise PublicationPending('Validator target mismatch; no push')

        existing = head()
        if existing is not None and existing != commit:
            return finish('misslyckad', 'Preview ref contains a different commit; no overwrite')
        for attempt in range(1 if resuming else 2):
            gate = call('kontrollera', p_test=result_data, p_mal_ref=ref)
            if gate.get('avstam') is True:
                result = reconcile()
                if result:
                    return result
                return finish('misslyckad', 'Reconciled: expected preview ref absent; no new push')
            if gate.get('ok') is not True or gate.get('steg') != 'pushar':
                raise PublicationRejected('Final database gate denied publication')
            check_identity(gate)
            if type(gate.get('ny')) is not bool:
                raise PublicationPending('Invalid gate response; no push')
            # An idempotent gate is not proof a previous push failed.
            if not gate['ny'] or existing == commit:
                result = reconcile()
                if result:
                    return result
            try:
                outcome = remote.push(trusted['typ'], snapshot, commit, ref)
            except Exception:
                outcome = 'unknown'
            result = reconcile()
            if result:
                return result
            if outcome == 'rejected':
                return finish('misslyckad', 'Remote push rejected; expected ref absent')
            if outcome == 'pushed':
                raise PublicationPending('Push acknowledged but ref not yet confirmed')
            if outcome != 'unknown':
                raise PublicationPending('Invalid push response; retain reconciliation state')
            # One bounded retry after a fresh final DB gate, never a blind push.
        raise PublicationPending('Push remains unknown after bounded reconciliation')
