#!/usr/bin/env python3
"""Trusted main-only GitHub completion collector. No task code or artifacts are executed."""
import datetime as dt
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

REPO = 'Carneteg/Project-Zeus'
REPO_ID = 1342799409
WORKFLOWS = {'.github/workflows/zeus-cloud-run.yml', '.github/workflows/zeus-project-build.yml'}
CONCLUSIONS = {'success', 'failure', 'cancelled', 'timed_out', 'neutral', 'skipped', 'startup_failure', 'action_required', 'stale'}
UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\Z')


class Unverified(ValueError):
    """Only fixed messages; never log a provider payload or credential."""


def require(value):
    if not value:
        raise Unverified('GitHub-underlaget är inte verifierat')


def timestamp(value):
    require(isinstance(value, str) and len(value) <= 40)
    try:
        out = dt.datetime.fromisoformat(value.replace('Z', '+00:00'))
        require(out.tzinfo is not None)
        return out
    except (ValueError, TypeError):
        raise Unverified('Ogiltig jobbtid') from None


def integer(value):
    return type(value) is int and value > 0


def validate_run(run, run_id):
    require(isinstance(run, dict) and run.get('id') == run_id and integer(run_id))
    require(run.get('repository', {}).get('id') == REPO_ID
            and run.get('repository', {}).get('full_name') == REPO
            and run.get('head_repository', {}).get('id') == REPO_ID)
    require(run.get('event') == 'workflow_dispatch' and run.get('head_branch') == 'main'
            and run.get('path') in WORKFLOWS and run.get('run_attempt') == 1
            and re.fullmatch('[a-f0-9]{40}', run.get('head_sha', '')) is not None)
    require(run.get('status') == 'completed' and run.get('conclusion') in CONCLUSIONS)


def collect(get, run_id):
    """Fetch every job for exactly one completed attempt and recheck the run afterwards."""
    require(integer(run_id))
    path = f'/actions/runs/{run_id}/attempts/1'
    before = get(path)
    validate_run(before, run_id)
    jobs, ids, total = [], set(), None
    for page in range(1, 12):
        data = get(f'{path}/jobs?per_page=100&page={page}')
        require(isinstance(data, dict) and type(data.get('total_count')) is int
                and 1 <= data['total_count'] <= 1000 and isinstance(data.get('jobs'), list))
        if total is None:
            total = data['total_count']
        require(total == data['total_count'])
        for job in data['jobs']:
            require(isinstance(job, dict) and integer(job.get('id')) and job['id'] not in ids
                    and job.get('run_id') == run_id and job.get('run_attempt') == 1
                    and job.get('status') == 'completed' and job.get('conclusion') in CONCLUSIONS)
            ids.add(job['id'])
            skipped = job['conclusion'] == 'skipped' and job.get('runner_id') in (None, 0)
            runner_label = None
            if not skipped:
                labels = job.get('labels')
                require(isinstance(labels, list) and len(labels) == 1
                        and labels[0] in ('ubuntu-latest', 'ubuntu-24.04', 'ubuntu-22.04')
                        and integer(job.get('runner_id')))
                # Only the standard GitHub-hosted Linux runners used by the two fixed workflows.
                require(str(job.get('runner_name', '')).startswith('GitHub Actions ')
                        and job.get('runner_group_id') == 0 and job.get('runner_group_name') == 'GitHub Actions')
                runner_label = labels[0]
                start, end = timestamp(job.get('started_at')), timestamp(job.get('completed_at'))
                require(timestamp(before.get('created_at')) <= start <= end <= timestamp(before.get('updated_at'))
                        and (end-start).total_seconds() <= 86400)
            jobs.append({key: job.get(key) for key in
                         ('id', 'run_id', 'status', 'conclusion', 'runner_id', 'runner_group_id', 'runner_group_name', 'started_at', 'completed_at')}
                        | {'attempt': 1, 'runner_label': runner_label})
        require(len(jobs) <= total)
        if len(jobs) == total:
            break
        require(len(data['jobs']) == 100)
    require(len(jobs) == total)
    after = get(path)
    validate_run(after, run_id)
    require(all(before.get(key) == after.get(key) for key in
                ('head_sha', 'run_attempt', 'status', 'conclusion', 'path', 'created_at', 'updated_at')))
    return {'repository': REPO, 'run_id': run_id, 'attempt': 1, 'branch': 'main',
            'workflow': before['path'], 'event': before['event'], 'sha': before['head_sha'],
            'status': 'completed', 'conclusion': before['conclusion'], 'total_count': total,
            'created_at': before['created_at'], 'updated_at': before['updated_at'],
            'jobs': sorted(jobs, key=lambda x: x['id'])}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_args, **_kwargs):
        raise Unverified('Oväntad omdirigering')


def request_json(url, headers, body=None, *, allow_no_content=False):
    raw = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=raw, headers=headers, method='GET' if raw is None else 'POST')
    try:
        with urllib.request.build_opener(NoRedirect).open(req, timeout=30) as response:
            data = response.read(2_000_001)
            require(len(data) <= 2_000_000)
            if response.status == 204:
                require(allow_no_content and raw is not None and not data)
                return None
            return json.loads(data)
    except Exception:
        raise Unverified('API-underlaget kunde inte hämtas') from None


def rpc(name, body):
    require(name in ('zeus_github_koppla_315', 'zeus_github_slutavrakna_315'))
    key = os.environ['SUPABASE_SERVICE_ROLE_KEY']
    return request_json('https://zxxxmxrhvhxpvgqebqhb.supabase.co/rest/v1/rpc/'+name,
                        {'Authorization': 'Bearer '+key, 'apikey': key, 'Content-Type': 'application/json'}, body,
                        allow_no_content=name == 'zeus_github_koppla_315')


def main():
    try:
        require(os.environ.get('GITHUB_REPOSITORY') == REPO and os.environ.get('GITHUB_REF') == 'refs/heads/main')
        mode = sys.argv[1] if len(sys.argv) == 2 else ''
        if mode == 'bind':
            require(os.environ.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
                    and os.environ.get('GITHUB_RUN_ATTEMPT') == '1'
                    and UUID.fullmatch(os.environ.get('ZEUS_KORNING_ID', '')) is not None)
            run_id = int(os.environ['GITHUB_RUN_ID'])
            require(run_id > 0)
            rpc('zeus_github_koppla_315', {'p_korning': os.environ['ZEUS_KORNING_ID'], 'p_run_id': run_id})
        else:
            require(mode == 'settle' and os.environ.get('GITHUB_EVENT_NAME') in ('workflow_run', 'workflow_dispatch'))
            run_id = int(os.environ['ZEUS_COMPLETED_RUN_ID'])
            token = os.environ['ZEUS_SETTLEMENT_GITHUB_TOKEN']
            def get(path):
                require(path.startswith(f'/actions/runs/{run_id}'))
                return request_json('https://api.github.com/repos/'+REPO+path,
                                    {'Authorization': 'Bearer '+token, 'Accept': 'application/vnd.github+json',
                                     'X-GitHub-Api-Version': '2022-11-28'})
            result = rpc('zeus_github_slutavrakna_315', {'p_receipt': collect(get, run_id)})
            require(isinstance(result, dict) and result.get('status') in ('bokford', 'pris_saknas', 'okopplad'))
            print('GitHub-avräkning: '+result['status'])
            return 0 if result['status'] == 'bokford' else 1
        return 0
    except Exception:
        print('GitHub-avräkning ej verifierad; reservationen ligger kvar.', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
