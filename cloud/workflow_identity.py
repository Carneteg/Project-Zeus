"""Trusted GitHub Actions invocation identity for Zeus cloud entry points.

This module validates only runner-provided ``GITHUB_*`` metadata.  It does not
authorize a database operation by itself; database leases and fences remain the
authority for every write.  Keeping the parser in one module prevents agent,
publisher and recovery jobs from accepting different ideas of the same run.
"""
from dataclasses import dataclass
import re

from cloud.publish_validate import PublicationRejected


REPOSITORY = 'Carneteg/Project-Zeus'
MAIN_REF = 'refs/heads/main'
SERVER_URL = 'https://github.com'
WORKFLOW_REFS = {
    f'{REPOSITORY}/.github/workflows/zeus-build-live.yml@{MAIN_REF}',
    f'{REPOSITORY}/.github/workflows/zeus-cloud-run.yml@{MAIN_REF}',
}
SHA = re.compile(r'[0-9a-f]{40}')


@dataclass(frozen=True)
class WorkflowInvocation:
    repository: str
    ref: str
    workflow_ref: str
    run_id: int
    run_attempt: int
    commit_sha: str


def _positive_decimal(value, *, maximum=None):
    if (not isinstance(value, str) or not value.isascii() or not value.isdigit()
            or value.startswith('0')):
        raise ValueError()
    number = int(value)
    if number <= 0 or (maximum is not None and number > maximum):
        raise ValueError()
    return number


def workflow_invocation(env):
    """Return one immutable invocation or fail before credentials are used."""
    try:
        repository = env.get('GITHUB_REPOSITORY')
        ref = env.get('GITHUB_REF')
        workflow_ref = env.get('GITHUB_WORKFLOW_REF')
        commit_sha = env.get('GITHUB_SHA')
        if (env.get('GITHUB_ACTIONS') != 'true'
                or env.get('GITHUB_SERVER_URL') != SERVER_URL
                or env.get('GITHUB_EVENT_NAME') != 'workflow_dispatch'
                or repository != REPOSITORY or ref != MAIN_REF
                or workflow_ref not in WORKFLOW_REFS
                or not isinstance(commit_sha, str)
                or SHA.fullmatch(commit_sha) is None):
            raise ValueError()
        run_id = _positive_decimal(env.get('GITHUB_RUN_ID'))
        run_attempt = _positive_decimal(env.get('GITHUB_RUN_ATTEMPT'), maximum=100)
        return WorkflowInvocation(repository, ref, workflow_ref, run_id,
                                  run_attempt, commit_sha)
    except (AttributeError, TypeError, ValueError):
        raise PublicationRejected('Trusted Zeus workflow identity invalid') from None


def workflow_identity(env):
    """Compatibility tuple for existing run/attempt database contracts."""
    invocation = workflow_invocation(env)
    return invocation.run_id, invocation.run_attempt
