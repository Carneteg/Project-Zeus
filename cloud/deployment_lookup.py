"""Read-only discovery of one preview, bound to trusted publication identity.

Instantiate only in reviewed infrastructure, using DB identity and reviewed
project configuration. Neither the bundle nor the preview page supplies these
values. A returned binding is NOT durable until stored by the control plane.
"""
import re
from urllib.parse import urlencode

from cloud.preview_flow import PreviewConfigurationError, _uuid
from cloud.preview_http import bounded_get
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import _json

PAGE_SIZE = 20
MAX_PAGES = 3
MAX_RESPONSE = 512000
PIN_FIELDS = {'task_id', 'commit', 'ref', 'project_id', 'team_id',
              'deployment_id', 'url', 'allowed_hosts'}


def _matches(pattern, value):
    return isinstance(value, str) and re.fullmatch(pattern, value) is not None


def _repo_id(value):
    if type(value) is int and value > 0:
        return str(value)
    if _matches(r'[1-9][0-9]{0,19}', value):
        return value
    return None


def _canonical_url(host):
    # Exactly one deployment label; no aliases, paths, ports, credentials or IDN.
    if not _matches(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.vercel\.app', host):
        raise ValueError()
    return 'https://' + host


class DeploymentLookup:
    def __init__(self, *, token, binding, pinned=None, get=bounded_get):
        try:
            config = _json(binding, 4096)
            if set(config) != {'task_id', 'commit', 'ref', 'team_id', 'project_id',
                               'repo_id', 'root_directory'}:
                raise ValueError()
            root = config['root_directory']
            if (not _uuid(config['task_id'])
                    or not _matches(r'[0-9a-f]{40}', config['commit'])
                    or not _matches(r'zeus/(?:p-[a-z0-9][a-z0-9-]{2,29}|b-[0-9a-f]{8})-[1-9][0-9]{0,19}', config['ref'])
                    or not _matches(r'team_[A-Za-z0-9]+', config['team_id'])
                    or not _matches(r'prj_[A-Za-z0-9]+', config['project_id'])
                    or _repo_id(config['repo_id']) is None
                    or (root is not None and (not _matches(r'[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*', root)
                                              or len(root) > 240))
                    or not isinstance(token, str) or not token or len(token) > 4096
                    or any(ord(c) <= 32 or ord(c) >= 127 for c in token)):
                raise ValueError()
            saved = None
            if pinned is not None:
                saved = _json(pinned, 4096)
                if (set(saved) != PIN_FIELDS
                        or any(saved[k] != config[k] for k in ('task_id', 'commit', 'ref', 'project_id', 'team_id'))
                        or not _matches(r'dpl_[A-Za-z0-9]+', saved['deployment_id'])
                        or not isinstance(saved['url'], str)
                        or not saved['url'].startswith('https://')):
                    raise ValueError()
                host = saved['url'][8:]
                if _canonical_url(host) != saved['url'] or saved['allowed_hosts'] != [host]:
                    raise ValueError()
        except Exception:
            raise PreviewConfigurationError('Trusted deployment lookup configuration invalid') from None
        self._config = config
        self._pinned = saved
        self._token = token
        self._get = get

    def _read(self, path):
        try:
            status, raw = self._get('api.vercel.com', path,
                {'Authorization': 'Bearer ' + self._token, 'Accept': 'application/json'}, MAX_RESPONSE)
            if type(status) is not int:
                raise ValueError()
            if status in (401, 403):
                raise PreviewConfigurationError('Vercel deployment lookup access denied')
            if status != 200 or not isinstance(raw, bytes):
                raise ValueError()
            return _json(raw, MAX_RESPONSE)
        except PreviewConfigurationError:
            raise
        except Exception:
            # Never return provider text: metadata can include environment values.
            raise PublicationPending('Vercel deployment lookup response unavailable') from None

    def __call__(self, task_id, commit, ref):
        config = self._config
        if (task_id, commit, ref) != tuple(config[k] for k in ('task_id', 'commit', 'ref')):
            raise PreviewConfigurationError('Deployment lookup publication identity mismatch')
        if self._pinned is not None:
            deployment = self._pinned['deployment_id']
        else:
            candidates = set()
            cursor = None
            for page in range(MAX_PAGES):
                query = {'teamId': config['team_id'], 'projectId': config['project_id'],
                         'branch': ref, 'sha': commit, 'limit': PAGE_SIZE}
                if cursor is not None:
                    query['until'] = cursor
                response = self._read('/v7/deployments?' + urlencode(query))
                rows = response.get('deployments')
                pagination = response.get('pagination')
                if (not isinstance(rows, list) or len(rows) > PAGE_SIZE
                        or not isinstance(pagination, dict) or 'next' not in pagination):
                    raise PublicationPending('Deployment search page invalid')
                for row in rows:
                    if (not isinstance(row, dict) or row.get('projectId') != config['project_id']
                            or not _matches(r'dpl_[A-Za-z0-9]+', row.get('uid'))
                            or row['uid'] in candidates):
                        raise PublicationPending('Deployment search identity invalid')
                    candidates.add(row['uid'])
                next_cursor = pagination['next']
                if next_cursor is None:
                    break
                if (not rows or type(next_cursor) is not int or next_cursor <= 0
                        or (cursor is not None and next_cursor >= cursor)
                        or page == MAX_PAGES - 1):
                    raise PublicationPending('Deployment search incomplete or pagination invalid')
                cursor = next_cursor
            if len(candidates) != 1:
                raise PublicationPending('No unique deployment for confirmed publication')
            deployment = next(iter(candidates))
        metadata = self._read('/v13/deployments/' + deployment + '?' + urlencode({
            'teamId': config['team_id'], 'withGitRepoInfo': 'true'}))
        try:
            source = metadata['gitSource']
            settings = metadata['projectSettings']
            host = metadata['url']
            url = _canonical_url(host)
            if (metadata.get('id') != deployment or metadata.get('projectId') != config['project_id']
                    or metadata.get('readyState') != 'READY' or 'target' not in metadata
                    or metadata['target'] is not None or metadata.get('deleted')
                    or not isinstance(source, dict) or source.get('type') != 'github'
                    or source.get('sha') != commit or source.get('ref') != ref
                    or _repo_id(source.get('repoId')) != _repo_id(config['repo_id'])
                    or not isinstance(settings, dict) or 'rootDirectory' not in settings
                    or settings['rootDirectory'] != config['root_directory']
                    or (self._pinned is not None and url != self._pinned['url'])):
                raise ValueError()
        except Exception:
            raise PublicationPending('Deployment metadata does not match trusted preview configuration') from None
        return {**{k: config[k] for k in ('task_id', 'commit', 'ref', 'team_id', 'project_id')},
                'deployment_id': deployment, 'url': url, 'allowed_hosts': [host]}
