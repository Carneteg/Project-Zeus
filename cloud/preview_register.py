"""Bind a confirmed publication to its independently observed deployment.

Inputs are trusted publication/DB records and reviewed deployment configuration,
never a bundle manifest or a project-authored JSON file. This function registers
only: verification leases and terminal status remain owned by migration 135.
"""
import re
from cloud.preview_flow import _uuid, _allowed_url
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected, _json


def register_published(*, trusted, publication, worker_id, resolve, observe, rpc):
    trusted = _json(trusted, 4096)
    publication = _json(publication, 4096)
    task = trusted.get('task_id')
    run = trusted.get('run_id')
    attempt = trusted.get('run_attempt')
    commit = trusted.get('commit_sha')
    if (not _uuid(task) or not _uuid(worker_id) or type(run) is not int or run <= 0
            or type(attempt) is not int or attempt <= 0 or not isinstance(commit, str)
            or not re.fullmatch(r'[0-9a-f]{40}', commit)):
        raise PublicationRejected('Preview registration identity invalid')
    if trusted.get('typ') == 'projekt':
        slug = trusted.get('projekt_slug')
        if not isinstance(slug, str) or not re.fullmatch(r'[a-z0-9][a-z0-9-]{2,29}', slug):
            raise PublicationRejected('Preview registration project invalid')
        ref = 'zeus/p-' + slug + '-' + str(run)
    elif trusted.get('typ') == 'zeus':
        ref = 'zeus/b-' + task[:8] + '-' + str(run)
    else:
        raise PublicationRejected('Preview registration type invalid')
    if (publication.get('steg') != 'publicerad' or publication.get('commit') != commit
            or publication.get('ref') != ref):
        raise PublicationRejected('Confirmed publication required for preview registration')
    try:
        project = _json(resolve(task, commit, ref), 4096)
        url = project.get('url')
        project_id = project.get('project_id')
        if (not _allowed_url(url, project.get('allowed_hosts'))
                or not isinstance(project_id, str)
                or not re.fullmatch(r'prj_[A-Za-z0-9]+', project_id)):
            raise ValueError()
        observed = _json(observe(url), 4096)
    except Exception:
        raise PublicationPending('Trusted deployment configuration or observation unavailable') from None
    # Do not invent an address from a branch or accept a URL supplied by the build.
    if (observed.get('source') != 'vercel_metadata'
            or observed.get('project_id') != project_id
            or observed.get('commit') != commit or observed.get('url') != url
            or type(observed.get('http_status')) is not int
            or observed['http_status'] != 200):
        raise PublicationPending('Deployment does not match confirmed publication')
    try:
        reply = rpc('zeus_moln_preview_registrera', {
            'p_task': task, 'p_worker': worker_id, 'p_run_id': run,
            'p_run_attempt': attempt, 'p_url': url})
    except DatabaseDenied:
        raise PublicationRejected('Database rejected preview registration') from None
    except Exception:
        raise PublicationPending('Preview registration acknowledgement unavailable') from None
    try:
        reply = _json(reply, 4096)
        if (not _uuid(reply.get('id')) or type(reply.get('ny')) is not bool
                or reply.get('status') not in ('vantar', 'verifierad', 'misslyckad', 'avbruten')):
            raise ValueError()
    except Exception:
        raise PublicationPending('Preview registration acknowledgement invalid') from None
    return {'preview_id': reply['id'], 'status': reply['status'], 'ny': reply['ny']}
