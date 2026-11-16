import copy
import unittest
from scripts import github_run_settlement as s

RUN = {'id': 42, 'repository': {'id': s.REPO_ID, 'full_name': s.REPO},
       'head_repository': {'id': s.REPO_ID}, 'event': 'workflow_dispatch', 'head_branch': 'main',
       'path': '.github/workflows/zeus-project-build.yml', 'run_attempt': 1, 'head_sha': 'a'*40,
       'status': 'completed', 'conclusion': 'success', 'created_at': '2026-11-14T10:00:00Z',
       'updated_at': '2026-11-14T10:06:00Z'}
JOB = {'id': 1, 'run_id': 42, 'run_attempt': 1, 'status': 'completed', 'conclusion': 'success',
       'runner_id': 123, 'runner_group_id': 0, 'runner_group_name': 'GitHub Actions', 'runner_name': 'GitHub Actions 123', 'labels': ['ubuntu-latest'],
       'started_at': '2026-11-14T10:00:00Z', 'completed_at': '2026-11-14T10:04:01Z'}


class API:
    def __init__(self, run=None, jobs=None, total=None, after=None):
        self.run = copy.deepcopy(RUN if run is None else run)
        self.jobs = copy.deepcopy([JOB] if jobs is None else jobs)
        self.total = len(self.jobs) if total is None else total
        self.after, self.reads = after, 0
        self.paths = []

    def __call__(self, path):
        self.paths.append(path)
        if path == '/actions/runs/42/attempts/1':
            self.reads += 1
            return copy.deepcopy(self.after if self.reads > 1 and self.after is not None else self.run)
        if not path.startswith('/actions/runs/42/attempts/1/jobs?per_page=100&page='):
            raise AssertionError('Expected the immutable first-attempt endpoint: '+path)
        page = int(path.split('page=')[-1])
        return {'total_count': self.total, 'jobs': self.jobs[(page-1)*100:page*100]}


class Completion(unittest.TestCase):
    def test_first_attempt_can_settle_while_latest_attempt_is_running(self):
        api = API()
        def get(path):
            if path == '/actions/runs/42':
                return RUN | {'run_attempt': 2, 'status': 'in_progress'}
            return api(path)
        receipt = s.collect(get, 42)
        self.assertEqual(receipt['attempt'], 1)
        self.assertEqual(api.paths, ['/actions/runs/42/attempts/1',
                                    '/actions/runs/42/attempts/1/jobs?per_page=100&page=1',
                                    '/actions/runs/42/attempts/1'])

    def test_full_job_time_includes_setup_and_post_actions(self):
        out = s.collect(API(), 42)
        self.assertEqual(out['jobs'][0]['completed_at'], '2026-11-14T10:04:01Z')
        self.assertEqual(out['total_count'], 1)

    def test_no_receipt_for_incomplete_or_foreign_run(self):
        for key, value in [('status', 'in_progress'), ('run_attempt', 2), ('path', '.github/workflows/evil.yml'),
                           ('head_branch', 'other'), ('event', 'pull_request'), ('conclusion', None),
                           ('repository', {'id': 4, 'full_name': s.REPO}), ('head_repository', {'id': 4}),
                           ('head_sha', 'bad')]:
            with self.subTest(key=key), self.assertRaises(s.Unverified):
                s.collect(API(run=RUN | {key: value}), 42)

    def test_partial_job_or_missing_times_stays_unknown(self):
        for key, value in [('status', 'in_progress'), ('run_id', 43), ('run_attempt', 2),
                           ('started_at', None), ('completed_at', None), ('completed_at', '2026-11-14T10:00:00'),
                           ('completed_at', '2026-11-14T09:59:00Z'), ('completed_at', '2026-11-14T10:07:00Z'),
                           ('labels', ['self-hosted', 'ubuntu-latest']), ('runner_name', 'self-hosted'),
                           ('runner_id', 0), ('runner_group_id', 1), ('runner_group_name', 'Default'), ('conclusion', None)]:
            with self.subTest(key=key), self.assertRaises(s.Unverified):
                s.collect(API(jobs=[JOB | {key: value}]), 42)

    def test_cancelled_failed_and_timed_out_jobs_keep_their_runtime(self):
        for status in ('cancelled', 'failure', 'timed_out'):
            out = s.collect(API(run=RUN | {'conclusion': status}, jobs=[JOB | {'conclusion': status}]), 42)
            self.assertEqual(out['jobs'][0]['completed_at'], JOB['completed_at'])

    def test_skipped_without_runner_is_explicitly_zero_not_missing_price(self):
        job = JOB | {'conclusion': 'skipped', 'runner_id': 0, 'labels': [], 'started_at': None, 'completed_at': None}
        self.assertIsNone(s.collect(API(jobs=[job]), 42)['jobs'][0]['runner_label'])

    def test_paginated_jobs_exactly_once(self):
        jobs = [JOB | {'id': n} for n in range(1, 102)]
        api = API(jobs=jobs)
        self.assertEqual(len(s.collect(api, 42)['jobs']), 101)
        self.assertTrue(any('page=2' in path for path in api.paths))
        with self.assertRaises(s.Unverified):
            s.collect(API(jobs=jobs[:100], total=101), 42)
        with self.assertRaises(s.Unverified):
            s.collect(API(jobs=[JOB, JOB]), 42)

    def test_no_zero_from_empty_or_unavailable_jobs(self):
        for api in (API(jobs=[]), API(jobs=[JOB], total=2)):
            with self.assertRaises(s.Unverified):
                s.collect(api, 42)
        def unavailable(_):
            raise s.Unverified('API failure')
        with self.assertRaises(s.Unverified):
            s.collect(unavailable, 42)

    def test_recheck_rejects_changed_first_attempt_receipt(self):
        for key, value in [('run_attempt', 2), ('status', 'in_progress'), ('updated_at', '2026-11-14T10:07:00Z')]:
            with self.subTest(key=key), self.assertRaises(s.Unverified):
                s.collect(API(after=RUN | {key: value}), 42)

class EntryPoint(unittest.TestCase):
    def test_bind_posts_once_and_accepts_real_empty_204(self):
        self.bind_http(204, b'', 0)

    def test_bind_does_not_accept_empty_200_or_http_failure(self):
        for status in (200, 401, 403, 500):
            with self.subTest(status=status):
                self.bind_http(status, b'', 1)

    def bind_http(self, status, response_body, expected_exit):
        import json
        import threading
        import urllib.request
        from http.server import BaseHTTPRequestHandler, HTTPServer
        from unittest.mock import patch
        requests = []
        class Handler(BaseHTTPRequestHandler):
            def do_POST(self):
                body = self.rfile.read(int(self.headers['Content-Length']))
                requests.append((self.path, json.loads(body)))
                self.send_response(status)
                self.end_headers()
                self.wfile.write(response_body)
            def log_message(self, *_args):
                pass
        server = HTTPServer(('127.0.0.1', 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), s.NoRedirect)
        class LocalTransport:
            def open(self, request, timeout):
                expected = 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/rest/v1/rpc/zeus_github_koppla_315'
                if request.full_url != expected:
                    raise AssertionError('Unexpected RPC target')
                local = urllib.request.Request('http://127.0.0.1:'+str(server.server_port)+'/bind',
                                               data=request.data, headers=dict(request.header_items()), method=request.method)
                return opener.open(local, timeout=timeout)
        env = self.env('workflow_dispatch') | {'GITHUB_RUN_ATTEMPT': '1', 'GITHUB_RUN_ID': '42',
              'ZEUS_KORNING_ID': '00000000-0000-4000-8000-000000000315',
              'SUPABASE_SERVICE_ROLE_KEY': 'synthetic-only'}
        try:
            with patch.dict(s.os.environ, env, clear=True), patch.object(s.sys, 'argv', ['tool', 'bind']), \
                    patch.object(s.urllib.request, 'build_opener', return_value=LocalTransport()):
                self.assertEqual(s.main(), expected_exit)
            self.assertEqual(requests, [('/bind', {'p_korning': env['ZEUS_KORNING_ID'], 'p_run_id': 42})])
        finally:
            server.shutdown()
            server.server_close()
            thread.join()

    def env(self, mode='workflow_run'):
        return {'GITHUB_REPOSITORY': s.REPO, 'GITHUB_REF': 'refs/heads/main',
                'GITHUB_EVENT_NAME': mode, 'ZEUS_COMPLETED_RUN_ID': '42',
                'ZEUS_SETTLEMENT_GITHUB_TOKEN': 'synthetic-only'}

    def test_no_rpc_before_complete_github_receipt(self):
        from unittest.mock import patch
        api = API(run=RUN | {'status': 'in_progress'})
        with patch.dict(s.os.environ, self.env(), clear=True), patch.object(s.sys, 'argv', ['tool', 'settle']), \
                patch.object(s, 'request_json', side_effect=lambda url, *_: api(url.split(s.REPO)[1])), \
                patch.object(s, 'rpc') as rpc:
            self.assertEqual(s.main(), 1)
            rpc.assert_not_called()

    def test_main_posts_the_full_receipt_once(self):
        from unittest.mock import patch
        api = API()
        with patch.dict(s.os.environ, self.env(), clear=True), patch.object(s.sys, 'argv', ['tool', 'settle']), \
                patch.object(s, 'request_json', side_effect=lambda url, *_: api(url.split(s.REPO)[1])), \
                patch.object(s, 'rpc', return_value={'status': 'bokford'}) as rpc:
            self.assertEqual(s.main(), 0)
            self.assertEqual(rpc.call_count, 1)
            self.assertEqual(rpc.call_args.args[0], 'zeus_github_slutavrakna_315')
            self.assertEqual(len(rpc.call_args.args[1]['p_receipt']['jobs']), 1)

    def test_pending_price_and_unlinked_run_are_not_reported_successful(self):
        from unittest.mock import patch
        for status in ('pris_saknas', 'okopplad'):
            with self.subTest(status=status), patch.dict(s.os.environ, self.env(), clear=True), \
                    patch.object(s.sys, 'argv', ['tool', 'settle']), patch.object(s, 'collect', return_value={}), \
                    patch.object(s, 'rpc', return_value={'status': status}):
                self.assertEqual(s.main(), 1)

    def test_untrusted_ref_and_event_never_reach_either_api(self):
        from unittest.mock import patch
        for key, value in [('GITHUB_REF', 'refs/pull/1/merge'), ('GITHUB_EVENT_NAME', 'pull_request'),
                           ('GITHUB_REPOSITORY', 'foreign/repo')]:
            with self.subTest(key=key), patch.dict(s.os.environ, self.env() | {key: value}, clear=True), \
                    patch.object(s.sys, 'argv', ['tool', 'settle']), patch.object(s, 'request_json') as api, \
                    patch.object(s, 'rpc') as rpc:
                self.assertEqual(s.main(), 1)
                api.assert_not_called()
                rpc.assert_not_called()
