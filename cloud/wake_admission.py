"""Fail-closed admission for unattended cloud wake events.

The event is only a wake-up hint. It grants no task, budget or capability;
the database claim/lease remains the sole execution authority.
"""
import argparse
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import stat
import uuid

REPOSITORY = 'Carneteg/Project-Zeus'
MAIN_REF = 'refs/heads/main'
WORKFLOW_REF = REPOSITORY + '/.github/workflows/zeus-cloud-run.yml@' + MAIN_REF
EVENT_TYPE = 'zeus-work-available'
QUEUE = 'agent_tasks'
MAX_EVENT_BYTES = 16_384
MAX_CLOCK_SKEW = timedelta(seconds=60)
MAX_WAKE_LIFETIME = timedelta(minutes=10)


class WakeRejected(ValueError):
    """Sanitized admission failure. Never contains payload data."""

    def __init__(self, code):
        self.code = code
        super().__init__('Cloud wake rejected: ' + code)


def _positive_int(value, maximum=None):
    try:
        number = int(value)
    except (TypeError, ValueError):
        return False
    return number > 0 and (maximum is None or number <= maximum) and str(number) == str(value)


def _timestamp(value):
    if not isinstance(value, str) or not value.endswith('Z'):
        raise WakeRejected('payload_time')
    try:
        parsed = datetime.fromisoformat(value[:-1] + '+00:00')
    except ValueError:
        raise WakeRejected('payload_time') from None
    if parsed.tzinfo != timezone.utc:
        raise WakeRejected('payload_time')
    return parsed


def _wake_id(value):
    if not isinstance(value, str) or len(value) > 36:
        raise WakeRejected('payload_wake_id')
    try:
        parsed = uuid.UUID(value)
    except (ValueError, AttributeError):
        raise WakeRejected('payload_wake_id') from None
    if parsed.version != 4 or str(parsed) != value:
        raise WakeRejected('payload_wake_id')
    return value


def trusted_identity(env):
    required = {
        'GITHUB_SERVER_URL': 'https://github.com',
        'GITHUB_REPOSITORY': REPOSITORY,
        'GITHUB_REF': MAIN_REF,
        'GITHUB_WORKFLOW_REF': WORKFLOW_REF,
    }
    if any(env.get(key) != value for key, value in required.items()):
        raise WakeRejected('workflow_identity')
    if env.get('GITHUB_EVENT_NAME') not in ('workflow_dispatch', 'repository_dispatch'):
        raise WakeRejected('event_name')
    if not _positive_int(env.get('GITHUB_RUN_ID')) or not _positive_int(env.get('GITHUB_RUN_ATTEMPT'), 100):
        raise WakeRejected('run_identity')
    if not re.fullmatch(r'[0-9a-f]{40}', env.get('GITHUB_SHA', '')):
        raise WakeRejected('commit_identity')


def read_event(path):
    try:
        event_path = Path(path)
        info = event_path.lstat()
        if not stat.S_ISREG(info.st_mode) or event_path.is_symlink() or info.st_size > MAX_EVENT_BYTES:
            raise WakeRejected('event_file')
        raw = event_path.read_bytes()
        if len(raw) > MAX_EVENT_BYTES:
            raise WakeRejected('event_file')
        value = json.loads(raw)
    except WakeRejected:
        raise
    except Exception:
        raise WakeRejected('event_file') from None
    if not isinstance(value, dict):
        raise WakeRejected('event_shape')
    return value


def admit(env, event, now=None):
    trusted_identity(env)
    now = now or datetime.now(timezone.utc)
    if env['GITHUB_EVENT_NAME'] == 'workflow_dispatch':
        if env.get('GITHUB_ACTOR') != 'Carneteg':
            raise WakeRejected('sender')
        return {'run': True, 'source': 'manual', 'wake_id': ''}

    required = {'action', 'client_payload', 'repository', 'sender'}
    if not required <= set(event):
        raise WakeRejected('event_shape')
    sender = event.get('sender')
    repository = event.get('repository')
    if (event.get('action') != EVENT_TYPE or not isinstance(sender, dict)
            or sender.get('login') != 'Carneteg' or sender.get('type') != 'User'
            or env.get('GITHUB_ACTOR') != sender.get('login')):
        raise WakeRejected('sender')
    if (not isinstance(repository, dict) or repository.get('full_name') != REPOSITORY
            or repository.get('private') is not True or repository.get('default_branch') != 'main'):
        raise WakeRejected('repository')
    payload = event.get('client_payload')
    expected = {'schema', 'wake_id', 'queue', 'not_before', 'expires_at'}
    if not isinstance(payload, dict) or set(payload) != expected:
        raise WakeRejected('payload_shape')
    if payload.get('schema') != 1 or payload.get('queue') != QUEUE:
        raise WakeRejected('payload_contract')
    wake_id = _wake_id(payload.get('wake_id'))
    not_before = _timestamp(payload.get('not_before'))
    expires_at = _timestamp(payload.get('expires_at'))
    if expires_at <= not_before or expires_at - not_before > MAX_WAKE_LIFETIME:
        raise WakeRejected('payload_window')
    if now + MAX_CLOCK_SKEW < not_before or now >= expires_at:
        raise WakeRejected('payload_freshness')
    return {'run': True, 'source': 'repository_dispatch', 'wake_id': wake_id}


def write_output(path, result):
    with Path(path).open('a', encoding='utf-8') as stream:
        stream.write('run=' + ('true' if result['run'] else 'false') + '\n')
        stream.write('source=' + result.get('source', '') + '\n')
        stream.write('wake_id=' + result.get('wake_id', '') + '\n')


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('--event', required=True)
    parser.add_argument('--output', required=True)
    args = parser.parse_args(argv)
    try:
        result = admit(os.environ, read_event(args.event))
        write_output(args.output, result)
        print(json.dumps({'admitted': True, 'source': result['source']}))
        return 0
    except WakeRejected as error:
        write_output(args.output, {'run': False})
        print(json.dumps({'admitted': False, 'reason': error.code}))
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
