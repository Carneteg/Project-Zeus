"""Read Vercel's production alias and its exact, immutable deployment.

Vercel REST endpoints:
https://vercel.com/docs/rest-api/aliases/get-an-alias
https://vercel.com/docs/rest-api/deployments/get-a-deployment-by-id-or-url
https://vercel.com/docs/rest-api/rolling-release/get-the-active-rolling-release-information-for-a-project

Only api.vercel.com receives credentials. The caller can test the returned
pinned deployment URL separately and use recheck after those tests.
Each observation samples the alias and the project's rolling release twice.
These are point-in-time reads.
The provider's alias timestamp is distinct from the caller's observation time.
When Vercel only supplies the creation time, an alias reassigned and restored
between reads may be undetectable.
"""

import re
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from urllib.parse import urlencode

from cloud.deployment_lookup import _canonical_url, _repo_id
from cloud.preview_http import bounded_get
from cloud.publish_validate import _json


MAX_RESPONSE = 512_000
DNS_LABEL = re.compile(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?')
TEAM_ID = re.compile(r'team_[A-Za-z0-9]{1,120}')
PROJECT_ID = re.compile(r'prj_[A-Za-z0-9]{1,120}')
DEPLOYMENT_ID = re.compile(r'dpl_[A-Za-z0-9]{1,120}')
ALIAS_ID = re.compile(r'[A-Za-z0-9_-]{1,128}')
REPO_ID = re.compile(r'[1-9][0-9]{0,19}')
SHA = re.compile(r'[0-9a-f]{40}')
ROLLING_REVISION = re.compile(r'(?:ABORTED|COMPLETE):([1-9][0-9]{0,15}):([1-9][0-9]{0,15})')

_ERROR_MESSAGES = {
    'invalid_config': 'Invalid production release configuration',
    'invalid_observation': 'Previous production observation does not match the requested scope',
    'provider_denied': 'Vercel metadata access denied',
    'provider_failed': 'Vercel metadata request failed',
    'alias_unavailable': 'Registered production alias unavailable',
    'deployment_unavailable': 'Production deployment unavailable',
    'invalid_alias': 'Vercel alias is not a direct assignment to the registered project',
    'alias_revision_unavailable': 'Vercel does not report when the alias assignment was last updated',
    'invalid_deployment': 'Vercel deployment does not match the registered production release',
    'alias_changed': 'Production alias or deployment changed between observations',
    'rolling_release_unavailable': 'Project rolling release information unavailable',
    'invalid_rolling_release': 'Vercel rolling release information is inconclusive',
    'rolling_release_active': 'Production has an active rolling release',
    'rolling_release_changed': 'Project rolling release changed between observations',
}


class ProductionReleaseError(ValueError):
    def __init__(self, code):
        self.code = code
        super().__init__(_ERROR_MESSAGES[code])


@dataclass(frozen=True, slots=True)
class ProductionObservation:
    alias: str
    team_id: str
    project_id: str
    repo_id: str
    sha: str
    deployment_id: str
    deployment_url: str
    alias_id: str
    alias_updated_at: int
    rolling_release_revision: str | None


def _matches(pattern, value):
    return isinstance(value, str) and pattern.fullmatch(value) is not None


def _hostname(value):
    if not isinstance(value, str) or not 1 <= len(value) <= 253:
        return False
    labels = value.split('.')
    return (len(labels) >= 2 and labels[-1][:1].isalpha()
            and all(DNS_LABEL.fullmatch(label) for label in labels))


def _timestamp(value):
    return type(value) is int and 0 < value <= 2**53 - 1


def _ordered_timestamps(started, updated):
    return _timestamp(started) and _timestamp(updated) and started <= updated


def _valid_rolling_revision(revision):
    if revision is None:
        return True
    match = ROLLING_REVISION.fullmatch(revision) if isinstance(revision, str) else None
    return match is not None and _ordered_timestamps(*map(int, match.groups()))


def _assignment_timestamp(metadata, *, require_updated_at=False):
    # The documented numeric timestamps are optional. `created` (ISO 8601)
    # is the documented fallback when the alias has no modification timestamp.
    if require_updated_at and metadata.get('updatedAt') is None:
        raise ProductionReleaseError('alias_revision_unavailable')
    for key in ('updatedAt', 'createdAt'):
        value = metadata.get(key)
        if value is not None:
            if not _timestamp(value):
                raise ProductionReleaseError('invalid_alias')
            return value
    created = metadata.get('created')
    if isinstance(created, str) and len(created) <= 40:
        try:
            stamp = datetime.fromisoformat(created.replace('Z', '+00:00'))
            if stamp.tzinfo is not None:
                value = (stamp - datetime(1970, 1, 1, tzinfo=timezone.utc)) // timedelta(milliseconds=1)
                if _timestamp(value):
                    return value
        except (OverflowError, ValueError):
            pass
    raise ProductionReleaseError('invalid_alias')


class ProductionReleaseObserver:
    def __init__(self, *, token, alias, team_id, project_id, repo_id, sha, get=bounded_get):
        # A GitHub repo ID is positive decimal. Validate the string length before
        # converting an int so out-of-range values are always configuration errors.
        repo = _repo_id(repo_id) if type(repo_id) is not int or 0 < repo_id < 10**20 else None
        if (not _hostname(alias) or not _matches(TEAM_ID, team_id) or not _matches(PROJECT_ID, project_id)
                or not _matches(REPO_ID, repo) or not _matches(SHA, sha)
                or not isinstance(token, str) or not 1 <= len(token) <= 4096
                or any(not 33 <= ord(char) <= 126 for char in token) or not callable(get)):
            raise ProductionReleaseError('invalid_config')
        self._scope = (alias, team_id, project_id, repo, sha)
        self._token = token
        self._get = get

    def _read(self, path, unavailable):
        try:
            status, body = self._get('api.vercel.com', path, {
                'Authorization': 'Bearer ' + self._token,
                'Accept': 'application/json',
                'Cache-Control': 'no-cache',
            }, MAX_RESPONSE)
        except Exception:
            raise ProductionReleaseError('provider_failed') from None
        if type(status) is not int:
            raise ProductionReleaseError('provider_failed')
        if status in (401, 403):
            raise ProductionReleaseError('provider_denied')
        if status == 404:
            raise ProductionReleaseError(unavailable)
        if status != 200 or not isinstance(body, bytes):
            raise ProductionReleaseError('provider_failed')
        try:
            return _json(body, MAX_RESPONSE)
        except Exception:
            # Provider failures, malformed responses, and raw metadata can all
            # carry details that must stay outside the observation and logs.
            raise ProductionReleaseError('provider_failed') from None

    def _alias(self, *, require_updated_at):
        alias, team_id, project_id, _, _ = self._scope
        query = urlencode({'teamId': team_id, 'projectId': project_id})
        row = self._read(f'/v4/aliases/{alias}?{query}', 'alias_unavailable')
        deployment_id = row.get('deploymentId')
        alias_id = row.get('uid')
        nested = row.get('deployment')
        if (row.get('alias') != alias or row.get('projectId') != project_id
                or not _matches(DEPLOYMENT_ID, deployment_id) or not _matches(ALIAS_ID, alias_id)
                or any(row.get(key) is not None for key in ('deletedAt', 'redirect', 'redirectStatusCode', 'microfrontends'))
                or (nested is not None and (not isinstance(nested, dict) or nested.get('id') != deployment_id))):
            raise ProductionReleaseError('invalid_alias')
        pin = (deployment_id, alias_id, _assignment_timestamp(row, require_updated_at=require_updated_at))
        return pin, nested.get('url') if nested is not None else None

    def _rolling_release(self):
        _, team_id, project_id, _, _ = self._scope
        query = urlencode({'teamId': team_id})
        row = self._read(f'/v1/projects/{project_id}/rolling-release?{query}', 'rolling_release_unavailable')
        if 'rollingRelease' not in row:
            raise ProductionReleaseError('invalid_rolling_release')
        release = row['rollingRelease']
        if release is None:
            return None
        if not isinstance(release, dict):
            raise ProductionReleaseError('invalid_rolling_release')
        state = release.get('state')
        if state == 'ACTIVE':
            raise ProductionReleaseError('rolling_release_active')
        started, updated = release.get('startedAt'), release.get('updatedAt')
        if (state not in ('ABORTED', 'COMPLETE') or release.get('substate') is not None
                or not _ordered_timestamps(started, updated)):
            raise ProductionReleaseError('invalid_rolling_release')
        return f'{state}:{started}:{updated}'

    def _deployment(self, deployment_id, alias_url):
        alias, team_id, project_id, repo_id, sha = self._scope
        query = urlencode({'teamId': team_id, 'withGitRepoInfo': 'true'})
        row = self._read(f'/v13/deployments/{deployment_id}?{query}', 'deployment_unavailable')
        source = row.get('gitSource')
        repo = row.get('gitRepo')
        team = row.get('team')
        host = row.get('url')
        if (row.get('id') != deployment_id or row.get('projectId') != project_id or row.get('ownerId') != team_id
                or (team is not None and (not isinstance(team, dict) or team.get('id') != team_id))
                or row.get('readyState') != 'READY' or row.get('target') != 'production'
                or row.get('readySubstate') not in (None, 'PROMOTED')
                or row.get('deletedAt') is not None or row.get('microfrontends') is not None
                or any(row.get(key) is not None and row[key] is not False for key in ('deleted', 'softDeletedByRetention'))
                or not isinstance(source, dict) or source.get('type') != 'github'
                or _repo_id(source.get('repoId')) != repo_id or source.get('sha') != sha
                or (repo is not None and (not isinstance(repo, dict) or repo.get('type') != 'github'
                                          or _repo_id(repo.get('repoId')) != repo_id))
                or host == alias or (alias_url is not None and host != alias_url)):
            raise ProductionReleaseError('invalid_deployment')
        try:
            return _canonical_url(host)
        except ValueError:
            raise ProductionReleaseError('invalid_deployment') from None

    def observe(self, *, require_updated_at=False):
        """Resolve and verify the current alias, then confirm the alias again."""
        return self._observe(require_updated_at=require_updated_at)

    def _observe(self, before=None, *, require_updated_at):
        pin, alias_url = self._alias(require_updated_at=require_updated_at)
        deployment_id, alias_id, alias_updated_at = pin
        if before is not None and pin != (before.deployment_id, before.alias_id, before.alias_updated_at):
            raise ProductionReleaseError('alias_changed')
        rolling_release_revision = self._rolling_release()
        if before is not None and rolling_release_revision != before.rolling_release_revision:
            raise ProductionReleaseError('rolling_release_changed')
        deployment_url = self._deployment(deployment_id, alias_url)
        if self._rolling_release() != rolling_release_revision:
            raise ProductionReleaseError('rolling_release_changed')
        confirm, confirm_url = self._alias(require_updated_at=require_updated_at)
        if confirm != pin or (confirm_url is not None and confirm_url != deployment_url.removeprefix('https://')):
            raise ProductionReleaseError('alias_changed')
        observation = ProductionObservation(*self._scope, deployment_id, deployment_url, alias_id, alias_updated_at,
                                           rolling_release_revision)
        if before is not None and observation != before:
            raise ProductionReleaseError('alias_changed')
        return observation

    def recheck(self, before, *, require_updated_at=False):
        """Require the same assignment and production deployment after the caller's tests."""
        if (type(before) is not ProductionObservation
                or (before.alias, before.team_id, before.project_id, before.repo_id, before.sha) != self._scope
                or not _matches(DEPLOYMENT_ID, before.deployment_id) or not _matches(ALIAS_ID, before.alias_id)
                or not _timestamp(before.alias_updated_at)
                or not _valid_rolling_revision(before.rolling_release_revision)
                or not isinstance(before.deployment_url, str) or not before.deployment_url.startswith('https://')):
            raise ProductionReleaseError('invalid_observation')
        pinned_host = before.deployment_url.removeprefix('https://')
        try:
            _canonical_url(pinned_host)
        except ValueError:
            raise ProductionReleaseError('invalid_observation') from None
        if pinned_host == before.alias:
            raise ProductionReleaseError('invalid_observation')
        return self._observe(before, require_updated_at=require_updated_at)
