"""Prepare M3 verification against migration 135; no live HTTP/RPC adapters.

rpc(name, args) is trusted infrastructure. resolve(task_id) returns trusted
project_id and exact allowed_hosts from project/deployment configuration.
observe(url) must independently read authenticated deployment metadata and a
bounded HTTP response, without forwarding secrets to the preview origin.
Never synthesize the observed commit from the expected commit or page input.
"""
import re
from urllib.parse import urlsplit
import uuid

from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected, _json


class PreviewConfigurationError(PublicationPending):
    """Infrastructure fault; preserve lease without submitting a failed result."""


def _uuid(value):
    try:
        return isinstance(value, str) and str(uuid.UUID(value)) == value
    except (ValueError, AttributeError):
        return False


def _allowed_url(url, hosts):
    try:
        parsed = urlsplit(url)
        return (isinstance(hosts, list) and 0 < len(hosts) <= 20
                and all(isinstance(h, str) for h in hosts)
                and isinstance(url, str) and len(url) <= 2000
                and not any(ord(c) <= 32 or ord(c) == 127 for c in url)
                and parsed.scheme == 'https' and parsed.hostname in hosts
                and parsed.netloc == parsed.hostname and not parsed.query
                and not parsed.fragment and not parsed.username and not parsed.password
                and parsed.port is None and bool(parsed.hostname)
                and re.fullmatch(r'[a-z0-9.-]+', parsed.hostname) is not None)
    except (ValueError, TypeError, AttributeError):
        return False


def verify_ready(*, worker_id, run_id, rpc, observe, resolve=None, resolve_lease=None, limit=1):
    """Take bounded DB leases, observe independently, submit evidence to the DB.

    Retries/terminal task state are owned by migration 135, not this client.
    A lost result ACK stays pending with the lease, never locally completed.
    No preview response text or raw adapter exception is persisted.
    """
    if not _uuid(worker_id) or type(run_id) is not int or run_id <= 0:
        raise PublicationRejected('Invalid verifier identity')
    if type(limit) is not int or limit != 1:
        raise PublicationRejected('Invalid lease limit')
    if (resolve is None) == (resolve_lease is None) or not callable(resolve_lease or resolve):
        raise PublicationRejected('Exactly one trusted preview resolver is required')

    def call(name, args):
        try:
            return rpc('zeus_moln_preview_' + name, args)
        except DatabaseDenied:
            raise PublicationRejected('Database preview gate rejected request') from None
        except Exception:
            raise PublicationPending('Preview database response unavailable') from None

    rows = call('forsok', {'p_worker': worker_id, 'p_run_id': run_id, 'p_antal': limit})
    try:
        rows = _json({'rows': rows}, 64000)['rows']
    except PublicationRejected:
        raise PublicationPending('Invalid preview lease response') from None
    if not isinstance(rows, list) or len(rows) > limit:
        raise PublicationPending('Invalid preview lease count')
    # Validate the entire batch before observing any origin or writing evidence.
    seen = set()
    for row in rows:
        if (not isinstance(row, dict) or not _uuid(row.get('preview_id'))
                or not _uuid(row.get('task_id')) or row['preview_id'] in seen
                or not isinstance(row.get('commit_sha'), str)
                or not re.fullmatch('[0-9a-f]{40}', row['commit_sha'])
                or type(row.get('forsok')) is not int or row['forsok'] < 1):
            raise PublicationPending('Invalid preview lease identity')
        seen.add(row['preview_id'])

    results = []
    for row in rows:
        ok = False
        evidence = None
        reason = 'Preview observation unavailable or not bound to project and commit'
        try:
            # A detached lease includes preview_id, needed by the 137 read port.
            # Keep the older task-only resolver for already reviewed callers.
            resolved = (resolve_lease(_json(row, 4096)) if resolve_lease is not None
                        else resolve(row['task_id']))
            project = _json(resolved, 4096)
        except Exception:
            raise PublicationPending('Trusted preview configuration unavailable') from None
        project_id = project.get('project_id')
        if (not isinstance(project_id, str) or not project_id or len(project_id) > 200
                or not isinstance(project.get('allowed_hosts'), list)
                or not project['allowed_hosts']
                or not all(isinstance(h, str) and h for h in project['allowed_hosts'])):
            raise PublicationPending('Trusted preview configuration invalid')
        try:
            if not _allowed_url(row.get('url'), project.get('allowed_hosts')):
                raise ValueError('unapproved address')
            observation = _json(observe(row['url']), 4096)
            ok = (observation.get('source') == 'vercel_metadata'
                  and observation.get('project_id') == project_id
                  and observation.get('url') == row['url']
                  and type(observation.get('http_status')) is int
                  and observation['http_status'] == 200
                  and observation.get('commit') == row['commit_sha'])
            if ok:
                evidence = {k: observation[k] for k in ('http_status', 'commit', 'url')}
        except PreviewConfigurationError:
            raise PublicationPending('Preview infrastructure unavailable') from None
        except Exception:
            # Expected deployment/transport failures go to DB's bounded retries.
            ok = False
        response = call('resultat', {'p_preview': row['preview_id'], 'p_worker': worker_id,
                                    'p_run_id': run_id, 'p_ok': ok, 'p_bevis': evidence,
                                    'p_orsak': None if ok else reason})
        response = _json(response, 4096)
        if response.get('status') not in ('vantar', 'verifierad', 'avbruten', 'misslyckad') or type(response.get('ny')) is not bool:
            raise PublicationPending('Preview result not confirmed')
        if response['status'] == 'verifierad' and not ok:
            raise PublicationPending('Contradictory preview result')
        results.append({'preview_id': row['preview_id'], 'status': response['status']})
    return results

